import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _domains = [
  'root',
  'file',
  'database',
  'sharedpref',
  'external',
  'device_root',
  'device_file',
  'device_database',
  'device_sharedpref',
];

String _read(String path) =>
    File('android/app/src/main/$path').readAsStringSync();

void _excludesEverything(String rules) {
  expect(rules, isNot(contains('<include')));
  for (final domain in _domains) {
    expect(rules, contains('<exclude domain="$domain" path="." />'));
  }
}

void main() {
  test('app data is left out of backups and device transfers', () {
    final manifest = _read('AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );

    final extraction = _read('res/xml/data_extraction_rules.xml');
    for (final section in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$section>(.*?)</$section>',
        dotAll: true,
      ).firstMatch(extraction);
      expect(body, isNotNull, reason: section);
      _excludesEverything(body!.group(1)!);
    }
    _excludesEverything(_read('res/xml/backup_rules.xml'));
  });
}
