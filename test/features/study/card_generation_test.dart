import 'dart:collection';

import 'package:explain_my_code/core/hash.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:explain_my_code/features/study/domain/fragments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';
import 'card_quality_test.dart'
    show
        goStruct,
        jsDestructured,
        jsDocComment,
        pyChain,
        pyDocstring,
        pyLongSignature,
        pyMultiLine;

/// Synthetic Dart file with [functions] short functions.
String functionsFile(int functions) {
  final b = StringBuffer();
  for (var i = 0; i < functions; i++) {
    b
      ..writeln('int compute$i(int value, List<int> items) {')
      ..writeln('  var total = value * $i;')
      ..writeln('  for (final item in items) {')
      ..writeln('    if (item > $i && item.isEven) {')
      ..writeln('      total += helper$i(item, total);')
      ..writeln('    }')
      ..writeln('  }')
      ..writeln('  return total - ${i * 3};')
      ..writeln('}')
      ..writeln();
  }
  return b.toString();
}

/// Synthetic Dart file whose classes repeat many identical lines.
String classesFile(int classes) {
  final b = StringBuffer();
  for (var c = 0; c < classes; c++) {
    b
      ..writeln('/// Class $c.')
      ..writeln('class Item$c {')
      ..writeln('  final int value;')
      ..writeln('  Item$c(this.value);')
      ..writeln('  int compute(int x) {')
      ..writeln('    if (x > value) {')
      ..writeln("      return x - value; // 'brace { in comment'")
      ..writeln('    } else if (x == value) {')
      ..writeln('      return 0;')
      ..writeln('    }')
      ..writeln('    final list = [for (var i = 0; i < x; i++) i * value];')
      ..writeln('    return list.fold(0, (a, b) => a + b);')
      ..writeln('  }')
      ..writeln('}')
      ..writeln();
  }
  return b.toString();
}

/// Lines of a file that count how often they are read.
class CountingLines extends ListBase<String> {
  CountingLines(this._lines);

  final List<String> _lines;
  int reads = 0;

  @override
  int get length => _lines.length;

  @override
  set length(int value) => throw UnsupportedError('read only');

  @override
  String operator [](int index) {
    reads++;
    return _lines[index];
  }

  @override
  void operator []=(int index, String value) =>
      throw UnsupportedError('read only');
}

List<CardDraft> generate(String path, String text) =>
    const CardGenerator().generate(
      SourceFile(
        path: path,
        language: detectLanguage(path),
        lines: splitLines(text),
      ),
      repoId: 7,
    );

/// Everything stored for the cards of one file, as one fingerprint.
(int, String) fingerprint(List<CardDraft> drafts) => (
  drafts.length,
  fnv64(
    [
      for (final d in drafts)
        [
          d.cardId,
          d.kind.name,
          d.path,
          d.startLine,
          d.endLine,
          d.fragmentHash,
          d.payload.toJson(),
        ].join('|'),
    ].join('\n'),
  ),
);

void main() {
  test('generated cards stay exactly the same (ids and payloads)', () {
    final inputs = <String, String>{
      'lib/shelf.dart': dartSample,
      'app.py': pythonSample,
      'src/a.js': jsSample,
      'README.md': markdownSample,
      'Python.gitignore': gitignoreSample,
      'config.yaml': yamlSample,
      'NOTES': plainSample,
      'm.py': pyDocstring,
      'p.js': jsDocComment,
      'w.py': pyLongSignature,
      'd.py': pyChain,
      'r.js': jsDestructured,
      'p.go': goStruct,
      's.py': pyMultiLine,
      for (final MapEntry(:key, :value) in sampleFiles.entries)
        'example/$key': value.trimLeft(),
      'lib/functions.dart': functionsFile(300),
      'lib/classes.dart': classesFile(60),
    };
    // Recorded with generator version 2. Different output changes card ids
    // or stored payloads, so it needs a new generatorVersion and new values.
    expect(generatorVersion, 2);
    const expected = {
      'lib/shelf.dart': (13, '8176772044184c0d'),
      'app.py': (10, 'c686b1f490e68357'),
      'src/a.js': (5, '6e94044dc74b3bf8'),
      'README.md': (2, '6bcf9111751f8c4c'),
      'Python.gitignore': (2, '830f5f091dc568da'),
      'config.yaml': (1, '355d443943c5a648'),
      'NOTES': (2, '6ce054e8f024635d'),
      'm.py': (2, 'fb49bd5a92d9c85c'),
      'p.js': (2, 'db5366ad730e8886'),
      'w.py': (2, 'f350dab53d7b2c9e'),
      'd.py': (3, 'c8e1577575b181e7'),
      'r.js': (2, 'd7976c4543c5369b'),
      'p.go': (1, 'f24a68289f08ee3c'),
      's.py': (2, '6511c4c7193f7dd5'),
      'example/lib/main.dart': (2, '40da65a6bc80b237'),
      'example/lib/shopping_list.dart': (10, 'b9b78f73ab11b320'),
      'example/tools/weekly_report.py': (10, '63783183485619d3'),
      'example/docs/GUIDE.md': (5, '82b43decc365e496'),
      'lib/functions.dart': (902, '7a9cedf02243e6fa'),
      'lib/classes.dart': (120, 'b319789afc858c71'),
    };
    expect({
      for (final MapEntry(:key, :value) in inputs.entries)
        key: fingerprint(generate(key, value)),
    }, expected);
  });

  test('generation reads each line a bounded number of times', () {
    int reads(int functions) {
      final lines = CountingLines(splitLines(functionsFile(functions)));
      final drafts = const CardGenerator().generate(
        SourceFile(
          path: 'lib/big.dart',
          language: detectLanguage('lib/big.dart'),
          lines: lines,
        ),
        repoId: 1,
      );
      expect(drafts.length, greaterThan(functions * 2));
      return lines.reads;
    }

    // 300 functions are 3000 lines and 300 fragments. Counting duplicate
    // lines for every fragment read the whole file 300 times.
    final small = reads(300);
    final large = reads(600);
    expect(small, lessThan(3000 * 40), reason: 'reads per line');
    expect(large / small, lessThan(2.5), reason: 'linear in the file size');
  });
}
