import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/structure/domain/folder_map.dart';
import 'package:explain_my_code/features/structure/domain/imports.dart';
import 'package:flutter_test/flutter_test.dart';

List<ImportEdge> parse(
  String path,
  String text,
  Set<String> files, {
  String? package,
}) => findImports(
  path,
  text.split('\n'),
  detectLanguage(path),
  ImportContext(files: files, dartPackage: package),
);

void main() {
  test('dart: relative, own package, sdk, external and parts', () {
    const text = '''
import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:demo_app/src/model.dart' show Model;
import '../util/strings.dart';
export 'widgets.dart';
part 'view.g.dart';
// import 'commented.dart';
/* import 'block.dart';
*/
import 'missing.dart';
''';
    final edges = parse('lib/ui/view.dart', text, {
      'lib/src/model.dart',
      'lib/util/strings.dart',
      'lib/ui/widgets.dart',
      'lib/ui/view.g.dart',
    }, package: 'demo_app');
    expect(
      [for (final e in edges) e.spec],
      [
        'dart:async',
        'package:flutter/widgets.dart',
        'package:demo_app/src/model.dart',
        '../util/strings.dart',
        'widgets.dart',
        'view.g.dart',
        'missing.dart',
      ],
    );
    expect(edges[0].resolution, ImportResolution.external);
    expect(edges[1].resolution, ImportResolution.external);
    expect(edges[2].target, 'lib/src/model.dart');
    expect(edges[3].target, 'lib/util/strings.dart');
    expect(edges[4].kind, ImportKind.export);
    expect(edges[5].kind, ImportKind.part);
    expect(edges[6].resolution, ImportResolution.unresolved);
    expect(edges[2].line, 3);
  });

  test('javascript and typescript resolve extensions and index files', () {
    const text = '''
import React from 'react';
import { a } from './a';
import './styles.css';
export * from '../lib';
const b = require('./b.js');
const lazy = () => import('./lazy');
''';
    final edges = parse('src/app/main.ts', text, {
      'src/app/a.tsx',
      'src/app/styles.css',
      'src/lib/index.ts',
      'src/app/b.ts',
      'src/app/lazy.js',
    });
    final targets = {for (final e in edges) e.spec: e.target};
    expect(targets['react'], isNull);
    expect(targets['./a'], 'src/app/a.tsx');
    expect(targets['./styles.css'], 'src/app/styles.css');
    expect(targets['../lib'], 'src/lib/index.ts');
    expect(targets['./b.js'], 'src/app/b.ts');
    expect(targets['./lazy'], 'src/app/lazy.js');
  });

  test('python: absolute, relative and sibling modules', () {
    const text = '''
import os, sys
from statistics import mean
from pkg.core import engine
from . import helpers, models as m
from ..shared.io import read
''';
    final edges = parse('pkg/web/views.py', text, {
      'pkg/core.py',
      'pkg/web/helpers.py',
      'pkg/web/models/__init__.py',
      'pkg/shared/io.py',
    });
    final targets = {for (final e in edges) e.spec: e.target};
    expect(targets.keys, containsAll(['os', 'sys', 'statistics']));
    expect(targets['os'], isNull);
    expect(targets['pkg.core'], 'pkg/core.py');
    expect(targets['.helpers'], 'pkg/web/helpers.py');
    expect(targets['.models'], 'pkg/web/models/__init__.py');
    expect(targets['..shared.io'], 'pkg/shared/io.py');
  });

  test('c includes, go and java packages, markdown links', () {
    final c = parse('src/main.c', '#include <stdio.h>\n#include "util.h"', {
      'src/util.h',
    });
    expect(c[0].resolution, ImportResolution.external);
    expect(c[1].target, 'src/util.h');

    final go = parse(
      'cmd/main.go',
      'import (\n  "fmt"\n  log "github.com/x/log"\n)',
      {},
    );
    expect([for (final e in go) e.spec], ['fmt', 'github.com/x/log']);

    final java = parse(
      'A.java',
      'import java.util.List;\nimport static a.B.c;',
      {},
    );
    expect([for (final e in java) e.spec], ['java.util.List', 'a.B.c']);

    final md = parse(
      'docs/README.md',
      'See [guide](guide.md#setup) and [site](https://example.com).',
      {'docs/guide.md'},
    );
    expect(md.single.target, 'docs/guide.md');
  });

  test('paths never leave the repository', () {
    expect(joinPath('a/b', '../../c.dart'), 'c.dart');
    expect(joinPath('a', '../../c.dart'), isNull);
    final edges = parse('main.dart', "import '../../etc/passwd';", {});
    expect(edges.single.resolution, ImportResolution.unresolved);
  });

  test('unsupported languages have no edges', () {
    expect(supportsImports(detectLanguage('notes.txt')), isFalse);
    expect(parse('notes.txt', 'import x', {}), isEmpty);
  });

  test('pubspec name and folder totals', () {
    expect(
      dartPackageName('# app\nname: demo_app\nversion: 1.0.0'),
      'demo_app',
    );
    final root = buildFolderMap(const [
      FolderFile(path: 'README.md', size: 10),
      FolderFile(path: 'lib/a.dart', size: 100),
      FolderFile(path: 'lib/src/b.dart', size: 50),
      FolderFile(path: 'lib/src/c.py', size: 5),
    ]);
    expect(root.fileCount, 4);
    expect(root.find('lib')!.fileCount, 3);
    expect(root.find('lib')!.bytes, 155);
    expect(root.find('lib/src')!.files, hasLength(2));
    expect(root.find('lib')!.topLanguages().first, 'Dart');
    expect(root.find('nope'), isNull);
  });
}
