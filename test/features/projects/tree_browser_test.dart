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
}
