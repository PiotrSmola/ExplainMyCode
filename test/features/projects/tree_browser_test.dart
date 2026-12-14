import 'dart:collection';

import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/features/projects/application/tree_browser.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_repo_source.dart';

/// Returns a truncated recursive tree and serves single directories.
class TruncatingSource extends FakeRepoSource {
  TruncatingSource() : super(files: {'x': 'y'});

  @override
  Future<RepoTree> tree(
    RepoRef ref,
    String treeSha, {
    bool recursive = true,
    String prefix = '',
    CancelToken? cancel,
  }) async {
    calls.add('tree $treeSha recursive=$recursive prefix=$prefix');
    if (recursive) {
      return RepoTree(sha: treeSha, entries: const [], truncated: true);
    }
    TreeEntry e(String name, TreeEntryType type) => TreeEntry(
      path: '$prefix$name',
      type: type,
      mode: type == TreeEntryType.tree ? '040000' : '100644',
      sha: '${prefix}sha-$name',
      size: 100,
    );
    if (treeSha == 'root') {
      return RepoTree(
        sha: treeSha,
        entries: [
          e('src', TreeEntryType.tree),
          e('README.md', TreeEntryType.blob),
        ],
        truncated: false,
      );
    }
    return RepoTree(
      sha: treeSha,
      entries: [e('app.py', TreeEntryType.blob)],
      truncated: false,
    );
  }
}

/// Tree entries that count how often they are read.
class CountingEntries extends ListBase<TreeEntry> {
  CountingEntries(this._entries);

  final List<TreeEntry> _entries;
  int reads = 0;

  @override
  int get length => _entries.length;

  @override
  set length(int value) => throw UnsupportedError('read only');

  @override
  TreeEntry operator [](int index) {
    reads++;
    return _entries[index];
  }

  @override
  void operator []=(int index, TreeEntry value) =>
      throw UnsupportedError('read only');
}

/// Returns the whole tree at once.
class CompleteSource extends FakeRepoSource {
  CompleteSource(this.entries) : super(files: {'x': 'y'});

  final List<TreeEntry> entries;

  @override
  Future<RepoTree> tree(
    RepoRef ref,
    String treeSha, {
    bool recursive = true,
    String prefix = '',
    CancelToken? cancel,
  }) async => RepoTree(sha: treeSha, entries: entries, truncated: false);
}

void main() {
  test(
    'a truncated tree falls back to directories with correct prefixes',
    () async {
      final source = TruncatingSource();
      final browser = TreeBrowser(
        source,
        sampleRepo,
        const RepoHead(commitSha: 'c', treeSha: 'root'),
      );
      await browser.load();
      expect(browser.complete, isFalse);
      expect((await browser.list('')).map((e) => e.path), ['src', 'README.md']);
      final src = await browser.list('src');
      expect(src.single.path, 'src/app.py');
      await browser.list('src');
      expect(
        source.calls.where((c) => c.contains('prefix=src/')),
        hasLength(1),
        reason: 'cached',
      );
      expect(
        browser.classifiedFiles().map((f) => f.path),
        containsAll(['README.md', 'src/app.py']),
      );
    },
  );

  test('a complete tree lists children without further requests', () async {
    final source = FakeRepoSource(
      files: {'a/b/c.py': 'x', 'a/d.py': 'y', 'e.md': 'z'},
    );
    final browser = TreeBrowser(
      source,
      sampleRepo,
      const RepoHead(commitSha: 'c', treeSha: 't'),
    );
    await browser.load();
    expect(browser.complete, isTrue);
    expect((await browser.list('')).map((e) => e.path), ['a', 'e.md']);
    expect((await browser.list('a')).map((e) => e.path), ['a/b', 'a/d.py']);
    expect(browser.fileCount('a'), 2);
    expect(source.calls.where((c) => c.startsWith('tree')), hasLength(1));
  });

  test('picker rebuilds do no work proportional to the whole tree', () async {
    final entries = CountingEntries([
      for (var d = 0; d < 20; d++)
        TreeEntry(
          path: 'pkg$d',
          type: TreeEntryType.tree,
          mode: '040000',
          sha: 'tree$d',
        ),
      for (var i = 0; i < 2000; i++)
        TreeEntry(
          path: 'pkg${i % 20}/src/file$i.dart',
          type: TreeEntryType.blob,
          mode: '100644',
          sha: 'blob$i',
          size: 100,
        ),
    ]);
    final browser = TreeBrowser(
      CompleteSource(entries),
      sampleRepo,
      const RepoHead(commitSha: 'c', treeSha: 't'),
    );
    await browser.load();
    final root = await browser.list('');
    expect(root, hasLength(20));
    // What the file picker does on every tap: all classified files once and
    // the file count twice for each folder row.
    for (var tap = 0; tap < 10; tap++) {
      expect(browser.classifiedFiles().where((f) => f.selectable), isNotEmpty);
      for (final dir in root) {
        expect(browser.fileCount(dir.path), 100);
        expect(browser.fileCount(dir.path), 100);
      }
    }
    expect(browser.fileCount('pkg3/src'), 100);
    expect(browser.fileCount('missing'), 0);
    expect(
      (await browser.list('pkg3/src')).map((e) => e.path),
      everyElement(startsWith('pkg3/src/file')),
    );
    expect(
      entries.reads,
      lessThan(entries.length * 5),
      reason: 'every entry is read a few times in total, not on every tap',
    );
    expect(
      identical(browser.classifiedFiles(), browser.classifiedFiles()),
      isTrue,
    );
  });

  test('a partial tree classifies again only after a new folder', () async {
    final browser = TreeBrowser(
      TruncatingSource(),
      sampleRepo,
      const RepoHead(commitSha: 'c', treeSha: 'root'),
    );
    await browser.load();
    final first = browser.classifiedFiles();
    expect(first.map((f) => f.path), ['README.md']);
    expect(identical(first, browser.classifiedFiles()), isTrue);
    await browser.list('src');
    expect(browser.classifiedFiles().map((f) => f.path), [
      'README.md',
      'src/app.py',
    ]);
    expect(browser.knownEntries.map((e) => e.path), [
      'src',
      'README.md',
      'src/app.py',
    ]);
  });
}
