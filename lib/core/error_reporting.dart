import 'package:flutter/foundation.dart';

/// Reports uncaught errors by type only, for release builds. The default
/// reports print the message, which can quote stored text: a
/// SqliteException lists the bound values, a FormatException the input.
void reportErrorTypesOnly({void Function(String message)? log}) {
  final write = log ?? debugPrint;
  FlutterError.onError = (details) {
    write('Uncaught error: ${details.exception.runtimeType}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    write('Uncaught error: ${error.runtimeType}');
    return true;
  };
}

/// Reports an error that the app handled and went on after, also by type
/// only, in every build: a FileSystemException names the file. [what] names
/// the step that failed in fixed words, never with stored data.
void reportHandledError(
  String what,
  Object error, {
  void Function(String message)? log,
}) {
  (log ?? debugPrint)('$what failed: ${error.runtimeType}');
}
