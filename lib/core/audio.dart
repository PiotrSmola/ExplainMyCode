import 'dart:async';

import 'package:flutter/services.dart';

/// Longest answer recording, enforced natively as well.
const maxRecording = Duration(seconds: 90);

sealed class AudioEvent {
  const AudioEvent();
}

/// The recorder stopped itself at [maxRecording].
class RecordingLimitReached extends AudioEvent {
  const RecordingLimitReached(this.duration);

  final Duration duration;
}

/// The app went to the background while recording; [duration] is null when
/// nothing usable was recorded.
class RecordingInterrupted extends AudioEvent {
  const RecordingInterrupted(this.duration);

  final Duration? duration;
}

class PlaybackFinished extends AudioEvent {
  const PlaybackFinished();
}

enum AudioErrorKind { permission, noSpace, failed, notFound }

class AudioException implements Exception {
  const AudioException(this.kind);

  final AudioErrorKind kind;
}

abstract interface class AudioRecorder {
  Future<bool> hasPermission();

  /// Shows the system prompt; call only after the user tapped "record".
  Future<bool> requestPermission();
  Future<void> start(String path, {Duration max = maxRecording});

  /// Returns the duration, or null when the result is empty.
  Future<Duration?> stop();
  Future<void> cancel();
  Future<void> play(String path);
  Future<void> stopPlayback();
  Stream<AudioEvent> get events;
}

/// Native Android MediaRecorder behind a method channel.
class ChannelAudioRecorder implements AudioRecorder {
  ChannelAudioRecorder() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'maxDurationReached':
          _events.add(
            RecordingLimitReached(
              Duration(milliseconds: call.arguments as int),
            ),
          );
        case 'interrupted':
          final ms = call.arguments as int?;
          _events.add(
            RecordingInterrupted(
              ms == null ? null : Duration(milliseconds: ms),
            ),
          );
        case 'playbackComplete':
          _events.add(const PlaybackFinished());
      }
    });
  }

  static const _channel = MethodChannel('explain_my_code/audio');
  final _events = StreamController<AudioEvent>.broadcast();

  @override
  Stream<AudioEvent> get events => _events.stream;

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw AudioException(switch (e.code) {
        'permission' => AudioErrorKind.permission,
        'noSpace' => AudioErrorKind.noSpace,
        'badPath' => AudioErrorKind.notFound,
        _ => AudioErrorKind.failed,
      });
    } on MissingPluginException {
      throw const AudioException(AudioErrorKind.failed);
    }
  }

  @override
  Future<bool> hasPermission() async =>
      await _call<bool>('hasPermission') ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _call<bool>('requestPermission') ?? false;

  @override
  Future<void> start(String path, {Duration max = maxRecording}) =>
      _call<void>('start', {'path': path, 'maxMs': max.inMilliseconds});

  @override
  Future<Duration?> stop() async {
    final ms = await _call<int>('stop');
    return ms == null ? null : Duration(milliseconds: ms);
  }

  @override
  Future<void> cancel() => _call<void>('cancel');

  @override
  Future<void> play(String path) => _call<void>('play', {'path': path});

  @override
  Future<void> stopPlayback() => _call<void>('stopPlayback');
}
