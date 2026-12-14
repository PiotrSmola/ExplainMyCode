import 'dart:io';

import 'package:explain_my_code/core/error_reporting.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release error reports name only the error type', () {
    final flutterHandler = FlutterError.onError;
    final platformHandler = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = flutterHandler;
      PlatformDispatcher.instance.onError = platformHandler;
    });
    final lines = <String>[];
    reportErrorTypesOnly(log: lines.add);

    FlutterError.onError!(
      FlutterErrorDetails(
        exception: const FormatException('def secret(): pass'),
        stack: StackTrace.current,
      ),
    );
    final handled = PlatformDispatcher.instance.onError!(
      StateError('INSERT INTO notes VALUES (my private note)'),
      StackTrace.current,
    );

    expect(handled, isTrue);
    expect(lines, [
      'Uncaught error: FormatException',
      'Uncaught error: StateError',
    ]);
  });

  test('handled errors name only the step and the error type', () {
    final lines = <String>[];

    reportHandledError(
      'Deleting a recording',
      const FileSystemException(
        'Cannot delete file',
        '/data/user/0/app/files/recordings/answer-1.m4a',
      ),
      log: lines.add,
    );

    expect(lines, ['Deleting a recording failed: FileSystemException']);
  });
}
