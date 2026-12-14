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
