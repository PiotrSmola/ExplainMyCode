import 'package:flutter/services.dart';

enum SaveResult { saved, cancelled, failed }

/// Saves a text file in a place chosen by the user.
abstract interface class DocumentSaver {
  Future<SaveResult> save({
    required String fileName,
    required String mimeType,
    required String text,
  });

  /// How a save ended that Android finished after the app had been closed
  /// while the file picker was open, or null. Answers once.
  Future<SaveResult?> takeInterrupted();
}

/// Uses the Android system file picker (Storage Access Framework), so the
/// app needs no storage permission and sees only the file the user created.
class ChannelDocumentSaver implements DocumentSaver {
  const ChannelDocumentSaver();

  static const _channel = MethodChannel('explain_my_code/platform');

  @override
  Future<SaveResult> save({
    required String fileName,
    required String mimeType,
    required String text,
  }) async {
    try {
      final saved = await _channel.invokeMethod<bool>('saveDocument', {
        'name': fileName,
        'mime': mimeType,
        'text': text,
      });
      return saved == true ? SaveResult.saved : SaveResult.cancelled;
    } on PlatformException {
      return SaveResult.failed;
    } on MissingPluginException {
      return SaveResult.failed;
    }
  }

  @override
  Future<SaveResult?> takeInterrupted() async {
    try {
      final outcome = await _channel.invokeMethod<String>(
        'takeInterruptedSave',
      );
      return switch (outcome) {
        'saved' => SaveResult.saved,
        'failed' => SaveResult.failed,
        _ => null,
      };
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
