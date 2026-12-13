import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio.dart';
import '../../../core/db/database.dart';
import '../../../l10n/strings.dart';
import '../application/providers.dart';

String formatClock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Records a spoken answer for one card. The microphone permission is asked
/// only after the record button is tapped. Recording stops when the panel
/// leaves the screen or the app goes to the background.
class RecorderPanel extends ConsumerStatefulWidget {
  const RecorderPanel({super.key, required this.cardId, this.sessionId});

  final String cardId;
  final String? sessionId;

  @override
  ConsumerState<RecorderPanel> createState() => _RecorderPanelState();
}

enum _Mode { idle, starting, recording }

class _RecorderPanelState extends ConsumerState<RecorderPanel> {
  _Mode _mode = _Mode.idle;
  String? _relPath;
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
  int? _playingId;
  String? _message;
  StreamSubscription<AudioEvent>? _events;
  late final AudioRecorder _recorder = ref.read(audioRecorderProvider);

  @override
  void initState() {
    super.initState();
    _events = _recorder.events.listen(_onEvent);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _events?.cancel();
    if (_mode == _Mode.recording) {
      // Leaving the view ends the recording; keep what was said.
      final rel = _relPath!;
      final store = ref.read(recordingStoreProvider);
      unawaited(
        _recorder.stop().then(
          (d) => store.save(
            relPath: rel,
            duration: d,
            cardId: widget.cardId,
            sessionId: widget.sessionId,
          ),
          onError: (_) => store.discard(rel),
        ),
      );
    }
    if (_playingId != null) unawaited(_recorder.stopPlayback());
    super.dispose();
  }

  void _onEvent(AudioEvent event) {
    if (!mounted) return;
    switch (event) {
      case RecordingLimitReached(:final duration):
        _finish(duration, limit: true);
      case RecordingInterrupted(:final duration):
        _finish(duration);
      case PlaybackFinished():
        setState(() => _playingId = null);
    }
  }

  Future<void> _start() async {
    final t = Strings.of(context)!;
    setState(() {
      _mode = _Mode.starting;
      _message = null;
    });
    try {
      if (!await _recorder.hasPermission() &&
          !await _recorder.requestPermission()) {
        setState(() {
          _mode = _Mode.idle;
          _message = t.micPermissionDenied;
        });
        return;
      }
      if (_playingId != null) {
        await _recorder.stopPlayback();
        _playingId = null;
      }
      final (path, rel) = await ref.read(recordingStoreProvider).newFile();
      await _recorder.start(path);
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      _relPath = rel;
      _elapsed = Duration.zero;
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _elapsed += const Duration(seconds: 1));
      });
      setState(() => _mode = _Mode.recording);
    } on AudioException catch (e) {
      if (!mounted) return;
      setState(() {
        _mode = _Mode.idle;
        _message = _errorText(t, e.kind);
      });
    }
  }

  Future<void> _stop() async {
    try {
      _finish(await _recorder.stop());
    } on AudioException {
      _finish(null);
    }
  }

  Future<void> _finish(Duration? duration, {bool limit = false}) async {
    _ticker?.cancel();
    _ticker = null;
    final rel = _relPath;
    _relPath = null;
    if (_mode != _Mode.recording || rel == null) return;
    setState(() => _mode = _Mode.idle);
    final kept = await ref
        .read(recordingStoreProvider)
        .save(
          relPath: rel,
          duration: duration,
          cardId: widget.cardId,
          sessionId: widget.sessionId,
        );
    if (!mounted) return;
    final t = Strings.of(context)!;
    setState(() {
      _message = !kept
          ? t.recordingEmpty
          : limit
          ? t.recordingLimit(maxRecording.inSeconds)
          : null;
    });
  }

  Future<void> _togglePlay(Recording r) async {
    final t = Strings.of(context)!;
    try {
      if (_playingId == r.id) {
        await _recorder.stopPlayback();
        setState(() => _playingId = null);
        return;
      }
      final path = await ref
          .read(recordingStoreProvider)
          .absolutePath(r.relPath);
      await _recorder.play(path);
      setState(() => _playingId = r.id);
    } on AudioException catch (e) {
      setState(() => _message = _errorText(t, e.kind));
    }
  }

  Future<void> _delete(Recording r) async {
    if (_playingId == r.id) {
      await _recorder.stopPlayback();
      _playingId = null;
    }
    await ref.read(recordingStoreProvider).delete(r);
  }

  String _errorText(Strings t, AudioErrorKind kind) => switch (kind) {
    AudioErrorKind.permission => t.micPermissionDenied,
    AudioErrorKind.noSpace => t.recordingNoSpace,
    AudioErrorKind.notFound => t.recordingMissing,
    AudioErrorKind.failed => t.recordingFailed,
  };

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final recordings =
        ref.watch(cardRecordingsProvider(widget.cardId)).value ?? const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.answerOutLoud, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            if (_mode == _Mode.recording)
              Row(
                children: [
                  Icon(
                    Icons.fiber_manual_record,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        '${formatClock(_elapsed)} / ${formatClock(maxRecording)}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('stop-recording'),
                    icon: const Icon(Icons.stop),
                    label: Text(t.stopRecording),
                    onPressed: _stop,
                  ),
                ],
              )
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('start-recording'),
                  icon: const Icon(Icons.mic_none),
                  label: Text(t.recordAnswer),
                  onPressed: _mode == _Mode.starting ? null : _start,
                ),
              ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            for (final (i, r) in recordings.indexed)
              ListTile(
                key: ValueKey('recording-$i'),
                contentPadding: EdgeInsets.zero,
                leading: IconButton(
                  key: ValueKey('play-$i'),
                  tooltip: _playingId == r.id
                      ? t.stopPlayback
                      : t.playRecording,
                  icon: Icon(
                    _playingId == r.id
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline,
                  ),
                  onPressed: () => _togglePlay(r),
                ),
                title: Text(t.recordingNumber(i + 1)),
                subtitle: Text(
                  formatClock(Duration(milliseconds: r.durationMs)),
                ),
                trailing: IconButton(
                  key: ValueKey('delete-recording-$i'),
                  tooltip: t.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(r),
                ),
              ),
            Text(t.recordingPrivacy, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
