import 'package:explain_my_code/features/changes/domain/line_diff.dart';
import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:flutter_test/flutter_test.dart';

String render(LineDiff d) => [
  for (final l in d.lines)
    '${switch (l.type) {
      DiffType.added => '+',
      DiffType.removed => '-',
      DiffType.same => ' ',
    }}${l.text}',
].join('\n');

void main() {
  test('modified, inserted and removed lines with numbers', () {
    final d = diffLines(['a', 'b', 'c', 'd', 'e'], ['a', 'B', 'c', 'e', 'f']);
    expect(render(d), ' a\n-b\n+B\n c\n-d\n e\n+f');
    expect(d.addedCount, 2);
    expect(d.removedCount, 2);
    final f = d.lines.last;
    expect((f.oldLine, f.newLine), (null, 5));
    final e = d.lines[5];
    expect((e.oldLine, e.newLine), (5, 4));
  });

  test('trailing whitespace and CRLF are not changes', () {
    final d = diffLines(['x\r', 'y  '], ['x', 'y']);
    expect(d.hasChanges, isFalse);
    expect(d.hunks(), isEmpty);
  });

  test('hunks merge close changes and keep context', () {
    final before = [for (var i = 1; i <= 30; i++) 'line $i'];
    final after = [...before];
    after[4] = 'changed 5';
    after[7] = 'changed 8';
    after[25] = 'changed 26';
    final hunks = diffLines(before, after).hunks(context: 2);
    expect(hunks, hasLength(2));
    expect(hunks.first.newRange, (3, 10));
    expect(hunks.last.newRange, (24, 28));
  });

  test('very different large files fall back to a whole replacement', () {
    final a = [for (var i = 0; i < 2000; i++) 'a$i'];
    final b = [for (var i = 0; i < 2000; i++) 'b$i'];
    final d = diffLines(a, b);
    expect(d.approximate, isTrue);
    expect(d.removedCount, 2000);
    expect(d.addedCount, 2000);
  });

  test('diff cost counts only the changed middle part', () {
    final lines = [for (var i = 0; i < 100; i++) 'line $i'];
    expect(diffCost(lines, lines), 1);
    expect(diffCost(lines, [...lines]..[50] = 'changed'), 4);
    final before = [for (var i = 0; i < 600; i++) 'old $i'];
    final after = [for (var i = 0; i < 600; i++) 'new $i'];
    expect(diffCost(before, after), 601 * 601);
    expect(diffCost(before, after), greaterThan(backgroundDiffCells));
    // Too large to align: replaced as a whole, which is cheap.
    final longer = [for (var i = 0; i < 2000; i++) 'other $i'];
    expect(diffCost(longer, [...after, ...after, ...after, ...after]), 0);
  });

  test('change cards describe a changed condition and value', () {
    const before = '''
def can_vote(age):
    if age >= 18:
        return True
    return False
''';
    final after = before.replaceFirst('age >= 18', 'age >= 16');
    final drafts = changeDrafts(
      repoId: 1,
      path: 'vote.py',
      language: detectLanguage('vote.py'),
      before: before.split('\n'),
      after: after.split('\n'),
    );
    expect(drafts, hasLength(1));
    final card = drafts.single;
    expect(card.kind, CardKind.change);
    expect((card.startLine, card.endLine), (1, 4));
    expect(card.payload.changedNew, [2]);
    expect(card.payload.changedOld, [2]);
    expect(card.payload.before[1], contains('>= 18'));
    final kinds = {for (final h in card.payload.hints) h.kind};
    expect(
      kinds,
      containsAll([HintKind.conditionChanged, HintKind.valueChanged]),
    );
    // The payload survives a round trip.
    final again = CardPayload.fromJson(card.payload.toJson());
    expect(again.before, card.payload.before);
    expect(again.beforeStart, 1);
  });

  test('comment-only changes do not make cards', () {
    final drafts = changeDrafts(
      repoId: 1,
      path: 'a.dart',
      language: detectLanguage('a.dart'),
      before: ['// old note', 'void f() {}'],
      after: ['// new note', 'void f() {}'],
    );
    expect(drafts, isEmpty);
  });
}
