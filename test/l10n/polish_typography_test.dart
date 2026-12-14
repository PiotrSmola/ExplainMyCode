import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one-letter Polish words stay with the next word', () {
    final strings = jsonDecode(
      File('lib/l10n/app_pl.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    // Polish typesetting keeps a, i, o, u, w and z off the end of a line, so
    // they are followed by a no-break space.
    final loose = RegExp(
      r'(?<![\p{L}\p{N}{])[aiouwz] (?=[\p{L}\p{N}{„(])',
      caseSensitive: false,
      unicode: true,
    );
    final found = [
      for (final MapEntry(:key, :value) in strings.entries)
        if (!key.startsWith('@') && value is String && loose.hasMatch(value))
          key,
    ];
    expect(found, isEmpty);
  });
}
