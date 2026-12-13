import 'dart:io';

import 'package:explain_my_code/app/version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the version shown in the app matches pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    final version = line.substring('version:'.length).trim();
    final build = version.split('+').last;
    expect(version, '$appVersion+$build');
    expect(int.parse(build), greaterThan(1));
  });
}
