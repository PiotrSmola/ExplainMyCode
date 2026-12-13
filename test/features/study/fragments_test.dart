import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:explain_my_code/features/study/domain/fragments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';

SourceFile file(String path, String text) => SourceFile(
  path: path,
  language: detectLanguage(path),
  lines: splitLines(text),
);

List<String> labels(String path, String text) =>
    findFragments(file(path, text)).map((f) => f.label).toList();

void main() {
  test('Dart: methods and top-level functions, braces in strings ignored', () {
    final f = findFragments(file('lib/shelf.dart', dartSample));
    expect(f.map((e) => e.label), [
      'bool isOverdue(Loan loan, DateTime today)',
      'int countOpen()',
      'void add(Loan loan)',
      'String describe( Loan loan, bool verbose, )',
    ]);
    final overdue = f.first;
    expect(overdue.kind, FragmentKind.function);
    expect(overdue.recognition, Recognition.heuristic);
    expect(
      file('x.dart', dartSample).line(overdue.startLine).trim(),
      startsWith('bool isOverdue'),
    );
    final describe = f.last;
    expect(describe.headerLines, 4, reason: 'multi-line signature');
    expect(f.every((e) => e.length >= 4 && e.length <= 30), isTrue);
  });

  test('Python: functions, methods with decorators, indentation blocks', () {
    final f = findFragments(file('app.py', pythonSample));
    expect(f.map((e) => e.label), [
      'def overdue(due, today)',
      'def count_open(self)',
      '@property def size(self)'.replaceFirst('@property ', ''),
    ]);
    final size = f.last;
    expect(
      file('app.py', pythonSample).line(size.startLine).trim(),
      '@property',
    );
  });

  test(
    'JavaScript: functions and arrow functions, object literals skipped',
    () {
      expect(labels('src/a.js', jsSample), [
        'export function overdue(due, today)',
        'export const total = (items) =>',
      ]);
    },
  );

  test('Markdown: sections by heading, fenced code is not a heading', () {
    final f = findFragments(file('README.md', markdownSample));
    expect(f.map((e) => e.label), ['Sample project', 'Installation']);
    expect(f.every((e) => e.kind == FragmentKind.section), isTrue);
  });

  test('gitignore and YAML: configuration blocks', () {
    expect(labels('Python.gitignore', gitignoreSample), [
      '# Byte-compiled / optimized files',
      '# Distribution / packaging',
    ]);
    final yaml = findFragments(file('pubspec.yaml', yamlSample));
    expect(yaml.map((e) => e.label), ['dependencies']);
    expect(yaml.single.kind, FragmentKind.configBlock);
  });

  test('a file without extension uses paragraphs', () {
    final f = findFragments(file('NOTES', plainSample));
    expect(f, hasLength(1));
    expect(f.single.recognition, Recognition.text);
    expect(f.single.startLine, 1);
  });

  test('license headers and import blocks are not fragments', () {
    const text =
        '// Copyright 2026 Someone\n// Licensed under the Apache License\n// See LICENSE\n// for details\n\nimport a;\nimport b;\nimport c;\nimport d;\n';
    expect(findFragments(file('x.txt', text)), isEmpty);
    expect(findFragments(file('x.java', text)), isEmpty);
  });

  test('long functions contribute inner blocks', () {
    final body = List.generate(40, (i) => '  step$i();').join('\n');
    final text =
        'void long() {\n$body\n  if (ready) {\n    a();\n    b();\n    c();\n  }\n}\n';
    final f = findFragments(file('x.dart', text));
    expect(f.single.kind, FragmentKind.block);
    expect(f.single.label, 'if (ready)');
  });
}
