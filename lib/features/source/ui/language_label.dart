import '../../../l10n/strings.dart';
import '../domain/language.dart';

/// The name of [language] as shown to the learner. Names of languages and
/// formats stay as they are; generic names are translated.
String languageLabel(Strings t, Language language) => switch (language.id) {
  'text' => t.languageText,
  'ignore' => t.languageIgnoreRules,
  _ => language.label,
};
