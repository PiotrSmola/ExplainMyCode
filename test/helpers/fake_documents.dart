import 'package:explain_my_code/core/documents.dart';

class FakeDocumentSaver implements DocumentSaver {
  FakeDocumentSaver({this.result = SaveResult.saved});

  SaveResult result;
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
    return result;
  }

  @override
  Future<SaveResult?> takeInterrupted() async {
    final outcome = interrupted;
    interrupted = null;
    return outcome;
  }
}
