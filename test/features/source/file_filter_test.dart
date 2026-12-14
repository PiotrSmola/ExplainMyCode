import 'dart:convert';

import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/source/domain/file_filter.dart';
import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:flutter_test/flutter_test.dart';

TreeEntry blob(String path, {int size = 2000, String mode = '100644'}) =>
    TreeEntry(
      path: path,
      type: TreeEntryType.blob,
      mode: mode,
      sha: 'a' * 40,
      size: size,
    );

/// Counts how often the suggestion ranking asks for a file's size, which it
/// does once for each score it computes.
class CountingFile extends FileInfo {
  CountingFile(FileInfo file, this.reads)
    : super(
        entry: file.entry,
        language: file.language,
        skip: file.skip,
        groups: file.groups,
      );

  final List<int> reads;

  @override
  int get size {
    reads[0]++;
    return super.size;
  }
}

void main() {
  test('language detection by extension and name, unknown is plain text', () {
    expect(detectLanguage('src/app.py').id, 'python');
    expect(detectLanguage('lib/main.dart').family, SyntaxFamily.braces);
    expect(detectLanguage('README.md').category, FileCategory.docs);
    expect(detectLanguage('Python.gitignore').id, 'ignore');
    expect(detectLanguage('Dockerfile').id, 'docker');
    expect(detectLanguage('scripts/run').id, 'text');
    expect(detectLanguage('weird.xyz'), plainText);
  });

  test('regular files are selectable, others carry a reason', () {
    expect(classifyEntry(blob('src/app.py')).selectable, isTrue);
    expect(classifyEntry(blob('run.sh', mode: '100755')).selectable, isTrue);
    expect(
      classifyEntry(blob('link', mode: '120000')).skip,
      SkipReason.symlink,
    );
    expect(
      classifyEntry(
        const TreeEntry(
          path: 'lib/sub',
          type: TreeEntryType.submodule,
          mode: '160000',
          sha: 'b',
        ),
      ).skip,
      SkipReason.submodule,
    );
    expect(classifyEntry(blob('logo.PNG')).skip, SkipReason.binary);
    expect(classifyEntry(blob('dist/app.min.js')).skip, SkipReason.minified);
    expect(classifyEntry(blob('package-lock.json')).skip, SkipReason.lockfile);
    expect(classifyEntry(blob('.env.production')).skip, SkipReason.secret);
    expect(classifyEntry(blob('config/id_rsa')).skip, SkipReason.secret);
    expect(classifyEntry(blob('lib/model.g.dart')).skip, SkipReason.generated);
    expect(
      classifyEntry(blob('big.py', size: 300 * 1024)).skip,
      SkipReason.tooLarge,
    );
    expect(classifyEntry(blob('empty.py', size: 0)).skip, SkipReason.empty);
  });

  test('directory groups are explicit filters', () {
    expect(classifyEntry(blob('node_modules/x/index.js')).groups, {
      DirectoryGroup.vendor,
    });
    expect(classifyEntry(blob('build/out.js')).groups, {DirectoryGroup.build});
    expect(classifyEntry(blob('tests/test_app.py')).groups, {
      DirectoryGroup.tests,
    });
    expect(classifyEntry(blob('src/app.test.ts')).groups, {
      DirectoryGroup.tests,
    });
    expect(classifyEntry(blob('src/generated/api.ts')).groups, {
      DirectoryGroup.generated,
    });
    expect(classifyEntry(blob('src/app.py')).groups, isEmpty);
  });

  test('suggestions prefer source files from different directories', () {
    final files = [
      blob('README.md', size: 3000),
      blob('src/core/a.py', size: 4000),
      blob('src/core/b.py', size: 4000),
      blob('src/web/c.py', size: 5000),
      blob('tests/test_a.py', size: 4000),
      blob('logo.png'),
      blob('setup.cfg', size: 300),
    ].map(classifyEntry);
    final picked = suggestFiles(files).map((f) => f.path).toList();
    expect(picked, hasLength(3));
    expect(picked, containsAll(['src/core/a.py', 'src/web/c.py']));
    expect(picked, isNot(contains('tests/test_a.py')));
    expect(picked, isNot(contains('logo.png')));
  });

  List<String> suggested(Map<String, int> sizes) => suggestFiles(
    sizes.entries.map((e) => classifyEntry(blob(e.key, size: e.value))),
  ).map((f) => f.path).toList();

  test('suggestions prefer the implementation of a small package', () {
    // sindresorhus/slugify 4.0.1: paths and sizes only.
    final picked = suggested({
      '.editorconfig': 175,
      '.gitattributes': 19,
      '.github/security.md': 175,
      '.github/workflows/main.yml': 421,
      '.gitignore': 23,
      '.npmrc': 19,
      'index.d.ts': 5609,
      'index.js': 9037,
      'license': 1117,
      'overridable-replacements.js': 139,
      'package.json': 1018,
      'readme.md': 5908,
      'test.js': 32184,
    });
    expect(picked.first, 'index.js');
    expect(picked, ['index.js', 'index.d.ts', 'readme.md']);
  });

  test('suggestions prefer main modules to settings and re-exports', () {
    // pallets/itsdangerous: paths and sizes only.
    final picked = suggested({
      '.devcontainer/devcontainer.json': 441,
      '.devcontainer/on-create-command.sh': 445,
      '.editorconfig': 233,
      '.github/ISSUE_TEMPLATE/bug-report.md': 643,
      '.github/pull_request_template.md': 822,
      '.github/workflows/tests.yaml': 1794,
      '.pre-commit-config.yaml': 629,
      'CHANGES.rst': 8069,
      'LICENSE.txt': 1475,
      'README.md': 1529,
      'docs/Makefile': 581,
      'docs/concepts.rst': 5230,
      'docs/conf.py': 1960,
      'docs/index.rst': 1616,
      'docs/serializer.rst': 3485,
      'pyproject.toml': 4444,
      'src/itsdangerous/__init__.py': 853,
      'src/itsdangerous/_json.py': 473,
      'src/itsdangerous/encoding.py': 1409,
      'src/itsdangerous/exc.py': 3201,
      'src/itsdangerous/serializer.py': 15563,
      'src/itsdangerous/signer.py': 9647,
      'src/itsdangerous/timed.py': 8087,
      'src/itsdangerous/url_safe.py': 2505,
      'tests/test_itsdangerous/test_signer.py': 3435,
      'uv.lock': 162288,
    });
    expect(
      picked,
      containsAll([
        'src/itsdangerous/serializer.py',
        'src/itsdangerous/signer.py',
      ]),
    );
    expect(picked, isNot(contains('docs/conf.py')));
    expect(picked, isNot(contains('src/itsdangerous/__init__.py')));
  });

  test('a tiny file elsewhere does not beat the main code', () {
    final picked = suggested({
      'lib/core.dart': 6000,
      'lib/parser.dart': 9000,
      'lib/printer.dart': 4000,
      'tool/run.dart': 175,
    });
    expect(picked, ['lib/core.dart', 'lib/parser.dart', 'lib/printer.dart']);
  });

  test('suggestions score every file once and keep their order', () {
    const names = ['main.dart', 'util.py', 'README.md', 'app.ts', 'notes.txt'];
    final reads = [0];
    final files = [
      for (var i = 0; i < 2000; i++)
        CountingFile(
          classifyEntry(
            blob(
              '${i.isEven ? 'src' : 'pkg${i % 7}'}/m${i % 37}/'
              'f$i.${names[i % names.length]}',
              size: 150 + (i * 7919) % 70000,
            ),
          ),
          reads,
        ),
    ];
    final picked = suggestFiles(files).map((f) => f.path).toList();
    expect(picked, [
      'src/m0/f1036.util.py',
      'src/m1/f1000.main.dart',
      'src/m10/f10.main.dart',
    ]);
    expect(reads[0], lessThanOrEqualTo(files.length));
  });

  group('decoding', () {
    test('UTF-8 with BOM and CRLF keeps line numbering', () {
      final result = decodeSource([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('a\r\nb\r\n\r\nc\n'),
      ]);
      expect(result, isA<DecodedText>());
      final text = result as DecodedText;
      expect(text.hadBom, isTrue);
      expect(splitLines(text.text), ['a', 'b', '', 'c']);
    });

    test(
      'binary, LFS pointers, other encodings and empty files are refused',
      () {
        DecodeProblem? problem(List<int> bytes) =>
            switch (decodeSource(bytes)) {
              DecodeFailure(:final problem) => problem,
              _ => null,
            };
        expect(
          problem([0x89, 0x50, 0x4E, 0x47, 0x00, 0x01]),
          DecodeProblem.binary,
        );
        expect(
          problem(
            utf8.encode(
              'version https://git-lfs.github.com/spec/v1\noid sha256:abc\nsize 12\n',
            ),
          ),
          DecodeProblem.lfsPointer,
        );
        expect(
          problem([0x7A, 0x61, 0xBF, 0xF3, 0xB3, 0x20]),
          DecodeProblem.encoding,
        );
        expect(problem([]), DecodeProblem.empty);
        expect(problem(utf8.encode('  \n \n')), DecodeProblem.empty);
      },
    );
  });
}
