import 'dart:async';
import 'dart:io';

import 'package:explain_my_code/core/audio.dart';

/// Records nothing: writes a few bytes to the requested file instead.
class FakeAudioRecorder implements AudioRecorder {
  bool permission = false;
  bool grantOnRequest = true;
  Duration nextDuration = const Duration(seconds: 4);
  String? recordingPath;
  String? playing;
  int permissionRequests = 0;

  /// When set, the permission prompt stays open until [releasePermission].
  bool holdPermission = false;
  Completer<void>? _prompt;
  final _events = StreamController<AudioEvent>.broadcast();

  @override
  Stream<AudioEvent> get events => _events.stream;

  void emit(AudioEvent event) => _events.add(event);

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (holdPermission) {
      final prompt = _prompt = Completer<void>();
      await prompt.future;
    }
    permission = grantOnRequest;
    return permission;
  }

  /// Answers the permission prompt held open by [holdPermission].
  void releasePermission() => _prompt?.complete();

  @override
  Future<void> start(String path, {Duration max = maxRecording}) async {
    if (!permission) throw const AudioException(AudioErrorKind.permission);
    recordingPath = path;
  }

  @override
  Future<Duration?> stop() async {
    final path = recordingPath;
    recordingPath = null;
    if (path == null) return null;
    File(path).writeAsBytesSync(List.filled(64, 1));
    return nextDuration;
  }

  @override
  Future<void> cancel() async => recordingPath = null;

  @override
  Future<void> play(String path) async => playing = path;

  @override
  Future<void> stopPlayback() async => playing = null;
}
