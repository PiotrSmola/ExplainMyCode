import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:explain_my_code/features/study/domain/fragments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';

SourceFile file(String path, String text) => SourceFile(
  path: path,
  language: detectLanguage(path),
  lines: splitLines(text),
);

List<CardDraft> cards(String path, String text) =>
    const CardGenerator().generate(file(path, text), repoId: 1);

void main() {
  test(
    'the same interface works for Dart, Python, JS, plain text and docs',
    () {
      for (final (path, text) in [
        ('lib/shelf.dart', dartSample),
        ('app.py', pythonSample),
        ('src/a.js', jsSample),
        ('NOTES', plainSample),
        ('README.md', markdownSample),
        ('Python.gitignore', gitignoreSample),
      ]) {
        final drafts = cards(path, text);
        expect(drafts, isNotEmpty, reason: path);
        for (final d in drafts) {
          expect(d.startLine, greaterThanOrEqualTo(1));
          expect(d.endLine, lessThanOrEqualTo(splitLines(text).length));
          for (final m in d.payload.masked) {
            expect(
              m,
              inInclusiveRange(d.startLine, d.endLine),
              reason: '$path ${d.kind}',
            );
            expect(splitLines(text)[m - 1].trim(), isNotEmpty);
          }
        }
      }
    },
  );

  test('recall masks a unique body line, never the signature', () {
    final drafts = cards(
      'app.py',
      pythonSample,
    ).where((d) => d.kind == CardKind.recall);
    final lines = splitLines(pythonSample);
    for (final d in drafts) {
      final masked = d.payload.masked.single;
      expect(masked, greaterThan(d.startLine));
      final text = lines[masked - 1].trim();
      expect(lines.where((l) => l.trim() == text), hasLength(1));
    }
  });

  test('condition cards hide only the condition expression', () {
    final drafts = cards(
      'lib/shelf.dart',
      dartSample,
    ).where((d) => d.kind == CardKind.condition).toList();
    expect(drafts, isNotEmpty);
    final d = drafts.first;
    final line = splitLines(dartSample)[d.payload.masked.single - 1];
    expect(
      line.substring(d.payload.maskStart!, d.payload.maskEnd!),
      '(loan.returnedAt != null)',
    );

    final py = cards(
      'app.py',
      pythonSample,
    ).firstWhere((d) => d.kind == CardKind.condition);
    final pyLine = splitLines(pythonSample)[py.payload.masked.single - 1];
    expect(
      pyLine.substring(py.payload.maskStart!, py.payload.maskEnd!),
      'due is None',
    );
  });

  test('explain cards show the signature and give self-check hints', () {
    final d = cards('lib/shelf.dart', dartSample).firstWhere(
      (d) =>
          d.kind == CardKind.explain &&
          d.payload.label.startsWith('int countOpen'),
    );
    expect(d.payload.visibleLines, 1);
    final kinds = d.payload.hints.map((h) => h.kind);
    expect(
      kinds,
      containsAll([HintKind.returns, HintKind.loops, HintKind.branches]),
    );
  });

  test('locate cards offer choices from the same file', () {
    final d = cards(
      'lib/shelf.dart',
      dartSample,
    ).firstWhere((d) => d.kind == CardKind.locate);
    expect(d.payload.choices.length, inInclusiveRange(3, 4));
    expect(d.payload.choices[d.payload.answer!], d.payload.label);
    expect(d.payload.probeLine, inInclusiveRange(d.startLine, d.endLine));
  });

  test('documentation sections become section cards, config is not called a function', () {
    final docs = cards('README.md', markdownSample);
    expect(docs.map((d) => d.kind).toSet(), {CardKind.section});
    final ignore = cards('Python.gitignore', gitignoreSample);
    expect(ignore.map((d) => d.kind), isNot(contains(CardKind.condition)));
    expect(
      ignore.every((d) => d.payload.fragmentKind == FragmentKind.configBlock),
      isTrue,
    );
  });

  test('generation is deterministic and identifiers depend on content', () {
    final a = cards('app.py', pythonSample).map((d) => d.cardId).toList();
    final b = cards('app.py', pythonSample).map((d) => d.cardId).toList();
    expect(a, b);
    expect(a.toSet(), hasLength(a.length), reason: 'unique ids');
    final shifted = cards(
      'app.py',
      '\n\n$pythonSample',
    ).map((d) => d.cardId).toList();
    expect(shifted, a, reason: 'moving code does not change identity');
    final other = const CardGenerator().generate(
      file('app.py', pythonSample),
      repoId: 2,
    );
    expect(
      other.first.cardId,
      isNot(a.first),
      reason: 'identity includes the repository',
    );
    expect(
      other.first.fragmentHash,
      cards('app.py', pythonSample).first.fragmentHash,
    );
  });

  test('payload survives a JSON round trip', () {
    for (final d in cards('lib/shelf.dart', dartSample)) {
      final copy = CardPayload.fromJson(d.payload.toJson());
      expect(copy.toJson(), d.payload.toJson());
    }
  });

  test('a manual range becomes cards', () {
    final f = file('NOTES', plainSample);
    final drafts = const CardGenerator().generate(
      f,
      repoId: 1,
      fragments: [manualFragment(f, 1, 4)],
    );
    expect(
      drafts.map((d) => d.kind),
      containsAll([CardKind.recall, CardKind.explain]),
    );
    expect(drafts.first.payload.recognition, Recognition.manual);
  });
}
