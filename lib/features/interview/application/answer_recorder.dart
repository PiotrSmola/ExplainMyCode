import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio.dart';
import '../../../core/db/database.dart';
import '../data/recording_store.dart';
import 'providers.dart';

/// The place of a spoken answer: a card at one position of a session. A
/// card that comes back later in the same session gets a recorder of its
/// own.
typedef AnswerSlot = ({String cardId, String sessionId, int position});

enum RecorderMode { idle, starting, recording }

/// What the panel tells about the last take or attempt.
enum RecorderNotice {
  saved,
  tooShort,
  limit,
  permission,
  noSpace,
  missing,
  failed,
}

class RecorderState {
  const RecorderState({
    this.mode = RecorderMode.idle,
    this.elapsed = Duration.zero,
    this.notice,
    this.playingId,
  });

  final RecorderMode mode;

  /// Length of the take in progress.
  final Duration elapsed;
  final RecorderNotice? notice;

  /// Recording being played back, if any.
  final int? playingId;

  RecorderState copyWith({
    RecorderMode? mode,
    Duration? elapsed,
    RecorderNotice? notice,
    bool clearNotice = false,
    int? playingId,
    bool clearPlaying = false,
  }) => RecorderState(
    mode: mode ?? this.mode,
    elapsed: elapsed ?? this.elapsed,
    notice: clearNotice ? null : (notice ?? this.notice),
    playingId: clearPlaying ? null : (playingId ?? this.playingId),
  );
}

/// The microphone for one [AnswerSlot], held outside the widgets that show
/// it, so that ending a take never depends on the order in which widgets
/// are disposed. The session keeps it while the card is shown, so a panel
/// scrolled out of view and built again later loses nothing.
///
/// Leaving the card ends a take the same way as the stop button: the
/// microphone goes off and the answer is kept, unless it is too short to
/// count. The session stops the recorder before it moves on; when nothing
/// shows the slot any more, the provider is disposed and stops it as well.
final answerRecorderProvider = NotifierProvider.autoDispose
    .family<AnswerRecorder, RecorderState, AnswerSlot>(AnswerRecorder.new);

class AnswerRecorder
    extends AutoDisposeFamilyNotifier<RecorderState, AnswerSlot> {
  static const _second = Duration(seconds: 1);

  late AudioRecorder _audio;
  late RecordingStore _store;
  StreamSubscription<AudioEvent>? _events;
  Timer? _ticker;

  /// File of the take in progress.
  String? _relPath;

  /// Mirrors [RecorderState.playingId] for the cleanup on dispose.
  int? _playing;

  /// Counts start attempts, so that one called off midway stops there.
  int _attempt = 0;

  /// Set once nothing shows the slot; the state may no longer change.
  bool _closed = false;

  @override
  RecorderState build(AnswerSlot arg) {
    _audio = ref.watch(audioRecorderProvider);
    _store = ref.watch(recordingStoreProvider);
    _closed = false;
    _events = _audio.events.listen(_onEvent);
    ref.onDispose(_close);
    return const RecorderState();
  }

  /// Asks for the microphone if needed and starts a take.
  Future<void> start() async {
    if (_closed || state.mode != RecorderMode.idle) return;
    final attempt = ++_attempt;
    // False once the slot is left or the attempt was called off.
    bool current() => !_closed && attempt == _attempt;
    state = state.copyWith(mode: RecorderMode.starting, clearNotice: true);
    try {
      if (!await _audio.hasPermission() && !await _audio.requestPermission()) {
        if (current()) {
          state = state.copyWith(
            mode: RecorderMode.idle,
            notice: RecorderNotice.permission,
          );
        }
        return;
      }
      if (!current()) return;
      if (_playing != null) {
        await _audio.stopPlayback();
        _setPlaying(null);
      }
      final (path, rel) = await _store.newFile();
      if (!current()) return;
      await _audio.start(path);
      if (!current()) {
        // The card was left while the microphone started: nothing was said
        // for it.
        await _audio.cancel();
        await _store.discard(rel);
        return;
      }
      _relPath = rel;
      _ticker = Timer.periodic(_second, (_) {
        if (!_closed) state = state.copyWith(elapsed: state.elapsed + _second);
      });
      state = const RecorderState(mode: RecorderMode.recording);
    } on AudioException catch (e) {
      if (!current()) return;
      state = state.copyWith(
        mode: RecorderMode.idle,
        notice: _noticeFor(e.kind),
      );
    }
  }

  /// Stops the take and keeps it, unless it is too short to count.
  Future<void> stop() => _finish(_stopMicrophone);

  /// Ends everything on this slot before its card is left: a take is
  /// stopped and kept as with [stop], a take that is still starting is
  /// called off and playback stops.
  Future<void> leave() async {
    if (state.mode == RecorderMode.starting) {
      _attempt++;
      state = state.copyWith(mode: RecorderMode.idle);
    }
    if (_playing != null) {
      _setPlaying(null);
      await _audio.stopPlayback();
    }
    await stop();
  }

  Future<void> togglePlay(Recording recording) async {
    if (_closed) return;
    try {
      if (_playing == recording.id) {
        await _audio.stopPlayback();
        _setPlaying(null);
        return;
      }
      final path = await _store.absolutePath(recording.relPath);
      await _audio.play(path);
      _setPlaying(recording.id);
    } on AudioException catch (e) {
      _setPlaying(null);
      if (!_closed) state = state.copyWith(notice: _noticeFor(e.kind));
    }
  }

  Future<void> delete(Recording recording) async {
    if (_playing == recording.id) {
      await _audio.stopPlayback();
      _setPlaying(null);
    }
    await _store.delete(recording);
  }

  void _setPlaying(int? id) {
    _playing = id;
    if (_closed) return;
    state = id == null
        ? state.copyWith(clearPlaying: true)
        : state.copyWith(playingId: id);
  }

  Future<Duration?> _stopMicrophone() async {
    try {
      return await _audio.stop();
    } on AudioException {
      return null;
    }
  }

  void _onEvent(AudioEvent event) {
    switch (event) {
      case RecordingLimitReached(:final duration):
        _finish(() async => duration, limit: true);
      case RecordingInterrupted(:final duration):
        _finish(() async => duration);
      case PlaybackFinished():
        if (_playing != null) _setPlaying(null);
    }
  }

  Future<void> _finish(
    Future<Duration?> Function() stopMicrophone, {
    bool limit = false,
  }) async {
    final rel = _relPath;
    if (rel == null) return;
    _relPath = null;
    _ticker?.cancel();
    _ticker = null;
    if (!_closed) state = state.copyWith(mode: RecorderMode.idle);
    final duration = await stopMicrophone();
    final kept = await _keep(rel, duration);
    if (_closed) return;
    state = state.copyWith(
      notice: !kept
          ? RecorderNotice.tooShort
          : limit
          ? RecorderNotice.limit
          : RecorderNotice.saved,
    );
  }

  Future<bool> _keep(String rel, Duration? duration) => _store.save(
    relPath: rel,
    duration: duration,
    cardId: arg.cardId,
    sessionId: arg.sessionId,
  );

  /// Nothing shows the slot any more. The provider can no longer change, so
  /// the take is finished without touching the state.
  void _close() {
    _closed = true;
    _events?.cancel();
    _events = null;
    _ticker?.cancel();
    _ticker = null;
    final rel = _relPath;
    _relPath = null;
    if (rel != null) {
      unawaited(
        _stopMicrophone()
            .then((duration) => _keep(rel, duration))
            .then<void>((_) {}, onError: (Object _) => _store.discard(rel)),
      );
    }
    if (_playing != null) {
      _playing = null;
      unawaited(_audio.stopPlayback().catchError((Object _) {}));
    }
  }

  static RecorderNotice _noticeFor(AudioErrorKind kind) => switch (kind) {
    AudioErrorKind.permission => RecorderNotice.permission,
    AudioErrorKind.noSpace => RecorderNotice.noSpace,
    AudioErrorKind.notFound => RecorderNotice.missing,
    AudioErrorKind.failed => RecorderNotice.failed,
  };
}
