import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/ui/language_label.dart';
import 'package:explain_my_code/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('generic language names follow the app language', () {
    final pl = lookupStrings(const Locale('pl'));
    final en = lookupStrings(const Locale('en'));
    expect(languageLabel(pl, plainText), 'Tekst');
    expect(languageLabel(en, plainText), 'Text');
    expect(
      languageLabel(pl, detectLanguage('.gitattributes')),
      'Reguły ignorowania',
    );
    expect(languageLabel(en, detectLanguage('.gitignore')), 'Ignore rules');
  });

  test('names of languages and formats stay as they are', () {
    final pl = lookupStrings(const Locale('pl'));
    for (final (path, name) in [
      ('lib/main.dart', 'Dart'),
      ('Makefile', 'Makefile'),
      ('Dockerfile', 'Dockerfile'),
      ('README.md', 'Markdown'),
    ]) {
      expect(languageLabel(pl, detectLanguage(path)), name);
    }
  });
}
