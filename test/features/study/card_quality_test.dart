import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:explain_my_code/features/study/domain/fragments.dart';
import 'package:flutter_test/flutter_test.dart';

// Rules found while reviewing generated cards by hand. Samples are synthetic.

SourceFile file(String path, String text) => SourceFile(
  path: path,
  language: detectLanguage(path),
  lines: splitLines(text),
);

List<CardDraft> cards(String path, String text) =>
    const CardGenerator().generate(file(path, text), repoId: 1);

List<String> masked(String path, String text, CardDraft d) {
  final f = file(path, text);
  return [for (final n in d.payload.masked) f.line(n).trim()];
}

const pyDocstring = '''
def matches(name, pattern):
    """Tell whether a name matches the pattern.

    Both values are normalized first
    if the platform needs it, and the
    comparison returns a boolean.
    """
    name = normalize(name)
    pattern = normalize(pattern)
    result = compare(name, pattern)
    return result
''';

const jsDocComment = '''
function pick(items, limit) {
  /*
   * Picks the first items.
   * if limit is missing, every item is returned
   */
  const count = limit ?? items.length
  const chosen = items.slice(0, count)
  log('picked', chosen.length)
  return chosen
}
''';

const pyLongSignature = '''
class Wrapper:
    def __init__(self,
                 width=70,
                 indent="",
                 tabs=True,
                 spaces=True,
                 endings=False,
                 long_words=True,
                 drop=True,
                 hyphens=True,
                 tab_size=8):
        self.width = width
        self.indent = indent
        self.tabs = tabs
        self.limit = max(1, width - len(indent))
''';

const pyChain = '''
def describe(value):
    total = 0
    for item in value:
        total += item
    if total > 100:
        label = "large"
        note = "check the input"
    elif total > 10:
        label = "medium"
        note = "fine"
    else:
        label = "small"
        note = "too few"
    report(label, note)
    return label
''';

const jsDestructured = '''
class Recorder {
  constructor ({
    maxEntries = 500,
    maxFiles = 3,
  } = {}) {
    this.maxEntries = maxEntries
    this.maxFiles = maxFiles
    this.start()
  }
}
''';

const goStruct = '''
type pair struct {
	key string
	val int
	ok  bool
}
''';

const pyMultiLine = '''
def search(pattern, root=None, deep=False):
    """Find paths."""
    check(pattern)
    prepare(root)
    return list(walk(pattern, root=root, deep=deep,
                     hidden=False))
''';

void main() {
  test('docstrings and block comments are never masked as code', () {
    for (final (path, text) in [
      ('m.py', pyDocstring),
      ('m.js', jsDocComment),
    ]) {
      final f = file(path, text);
      final prose = proseLines(f);
      for (final d in cards(path, text)) {
        for (final n in d.payload.masked) {
          expect(prose, isNot(contains(n)), reason: '$path ${d.kind} $n');
        }
      }
      final condition = cards(
        path,
        text,
      ).where((d) => d.kind == CardKind.condition);
      expect(condition, isEmpty, reason: 'the only "if" is in prose: $path');
    }
  });

  test('self-check hints ignore words in docstrings', () {
    final explain = cards(
      'm.py',
      pyDocstring,
    ).firstWhere((d) => d.kind == CardKind.explain);
    final returns = explain.payload.hints.firstWhere(
      (h) => h.kind == HintKind.returns,
    );
    expect(returns.count, 1);
  });

  test('a long signature is the header and is never asked for', () {
    final f = findFragments(file('w.py', pyLongSignature));
    final init = f.firstWhere((e) => e.label.startsWith('def __init__'));
    expect(init.headerLines, 10);
    for (final d in cards('w.py', pyLongSignature)) {
      for (final n in d.payload.masked) {
        expect(n, greaterThan(init.startLine + init.headerLines - 1));
      }
    }
  });

  test('a destructured parameter belongs to the constructor header', () {
    final f = findFragments(file('r.js', jsDestructured));
    final ctor = f.firstWhere((e) => e.label.startsWith('constructor'));
    expect(ctor.startLine, 2);
    expect(ctor.headerLines, 4);
    expect(ctor.label, contains('maxFiles = 3'));
    final recall = cards(
      'r.js',
      jsDestructured,
    ).where((d) => d.kind == CardKind.recall && d.startLine == 2);
    for (final d in recall) {
      expect(masked('r.js', jsDestructured, d).single, startsWith('this.'));
    }
  });

  test('if, elif and else form one block when the function is long', () {
    final long = pyChain.replaceFirst(
      '    total = 0\n',
      '    total = 0\n${List.filled(20, '    total += 0\n').join()}',
    );
    final blocks = findFragments(file('d.py', long))
        .where((f) => f.kind == FragmentKind.block)
        .toList();
    final chain = blocks.firstWhere((b) => b.label == 'if total > 100');
    final lines = file('d.py', long).range(chain.startLine, chain.endLine);
    expect(lines.last.trim(), 'note = "too few"');
    expect(blocks.where((b) => b.label.startsWith('el')), isEmpty);
  });

  test('labels drop a leading closing brace', () {
    const js = '''
function load(path) {
  let data = null
  try {
    data = read(path)
    data = parse(data)
    check(data)
  } catch (err) {
    report(err)
    data = fallback(path)
    retry(path)
  }
  return data
}
''';
    final long = js.replaceFirst(
      '  let data = null\n',
      '  let data = null\n${List.filled(24, '  step()\n').join()}',
    );
    final labels = findFragments(file('l.js', long)).map((f) => f.label);
    expect(labels, contains('try'));
    expect(labels.where((l) => l.startsWith('}')), isEmpty);
    expect(labels, isNot(contains('catch (err)')), reason: 'joined to try');
  });

  test('no recall card for trivia only', () {
    expect(
      cards('p.go', goStruct).where((d) => d.kind == CardKind.recall),
      isEmpty,
    );
  });

  test('a statement over several lines is hidden as a whole', () {
    final recall = cards(
      's.py',
      pyMultiLine,
    ).firstWhere((d) => d.kind == CardKind.recall);
    expect(masked('s.py', pyMultiLine, recall), [
      'return list(walk(pattern, root=root, deep=deep,',
      'hidden=False))',
    ]);
  });

  test('a shell glob is not a block comment', () {
    const sh = r'''
deploy() {
  cp build/* dist/
  local target="dist/app"
  if [ -d "$target" ]; then
    echo "ready"
  fi
  sync_files "$target" --all
  return 0
}
''';
    final f = file('deploy.sh', sh);
    expect(proseLines(f), isEmpty);
    expect(
      cards('deploy.sh', sh).where((d) => d.kind == CardKind.condition),
      isNotEmpty,
    );
  });
}
