import 'package:explain_my_code/core/documents.dart';

class FakeDocumentSaver implements DocumentSaver {
  FakeDocumentSaver({this.result = SaveResult.saved});

  SaveResult result;

  /// When set, saving throws it.
  Object? error;
  final saved = <({String fileName, String mimeType, String text})>[];

  /// Outcome reported once by [takeInterrupted].
  SaveResult? interrupted;

  @override
  Future<SaveResult> save({
    required String fileName,
    required String mimeType,
    required String text,
  }) async {
    saved.add((fileName: fileName, mimeType: mimeType, text: text));
    if (error case final error?) throw error;
    return result;
  }

  @override
  Future<SaveResult?> takeInterrupted() async {
    final outcome = interrupted;
    interrupted = null;
    return outcome;
  }
}
