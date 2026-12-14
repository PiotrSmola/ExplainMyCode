import 'package:explain_my_code/core/background.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/structure/application/structure_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import '../study/card_repository_test.dart' show storeVersion;

/// Records which versions had their stored tree read.
class CountingLibrary extends LibraryRepository {
  CountingLibrary(super.db);

  final treeReads = <String>[];

  @override
  Future<List<Entry>> entries(int repoId, String commitSha) {
    treeReads.add(commitSha);
    return super.entries(repoId, commitSha);
  }
}

/// Stores a version with [count] files and no studied files.
Future<void> storeLargeVersion(
  LibraryRepository library,
  String commit,
  int count,
) async {
  await library.saveSnapshot(
    metadata: sampleMetadata,
    head: RepoHead(commitSha: commit, treeSha: 'tree$commit'),
    entries: [
      for (var i = 0; i < count; i++)
        TreeEntry(
          path: 'pkg${i % 10}/src/file_$i.dart',
          type: TreeEntryType.blob,
          mode: '100644',
          sha: i.toRadixString(16).padLeft(40, '0'),
          size: 100,
        ),
    ],
    complete: true,
  );
  await library.activate(42, commit);
}

void main() {
  late AppDatabase db;
  late CountingLibrary library;
  late ProviderContainer container;
  var background = 0;

  Future<R> recordingRunner<R>(R Function() task) async {
    background++;
    return task();
  }

  ProviderContainer start({BackgroundRunner? runner}) {
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        libraryProvider.overrideWithValue(library),
        backgroundRunnerProvider.overrideWithValue(runner ?? recordingRunner),
      ],
    );
    container.listen(projectTreeProvider(42), (_, _) {});
    return container;
  }

  /// Waits until the tree of project 42 matches [test].
  Future<ProjectTree> treeWhere(bool Function(ProjectTree tree) test) async {
    for (var i = 0; i < 500; i++) {
      final tree = container.read(projectTreeProvider(42)).valueOrNull;
      if (tree != null && test(tree)) return tree;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('the project tree did not change as expected');
  }

  setUp(() {
    db = memoryDatabase();
    library = CountingLibrary(db);
    background = 0;
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('changes of study files keep the folder map of the version', () async {
    await storeVersion(library, 'c1', {
      'lib/a.dart': ('b1', 'void a() {}\n'),
      'lib/src/b.dart': ('b2', 'void b() {}\n'),
    });
    start();
    final first = await treeWhere((_) => true);
    expect(first.studied, {'lib/a.dart', 'lib/src/b.dart'});
    expect(first.root.find('lib/src')!.fileCount, 1);

    // Unrelated to the tree: a stored text and a pinned file.
    await library.cacheSource(42, 'b9', 'name: other\n');
    final second = await treeWhere((tree) => !identical(tree, first));
    await library.setPinned(42, 'lib/a.dart', true);
    final third = await treeWhere((tree) => !identical(tree, second));

    expect(identical(second.root, first.root), isTrue);
    expect(identical(third.root, first.root), isTrue);
    expect(identical(third.blobs, first.blobs), isTrue);
    expect(library.treeReads, ['c1']);

    // A new version is mapped again.
    await storeVersion(library, 'c2', {
      'lib/a.dart': ('b1', 'void a() {}\n'),
      'lib/c.dart': ('b3', 'void c() {}\n'),
    });
    final next = await treeWhere((tree) => tree.repo.activeCommit == 'c2');
    expect(identical(next.root, first.root), isFalse);
    expect(next.blobs.keys, containsAll(['lib/a.dart', 'lib/c.dart']));
    expect(next.root.find('lib/src'), isNull);
    expect(library.treeReads, ['c1', 'c2']);
  });

  test('only large versions are mapped with the background runner', () async {
    await storeVersion(library, 'c1', {'README.md': ('b1', '# Title\n')});
    start();
    await treeWhere((_) => true);
    expect(background, 0);

    await storeLargeVersion(library, 'c2', backgroundTreeFiles + 1);
    final large = await treeWhere((tree) => tree.repo.activeCommit == 'c2');
    expect(background, 1);
    expect(large.root.fileCount, backgroundTreeFiles + 1);
    expect(large.blobs, hasLength(backgroundTreeFiles + 1));
  });

  test('the default runner maps a large version in another isolate', () async {
    await storeLargeVersion(library, 'c1', 6000);
    start(runner: runInIsolate);
    final tree = await treeWhere((_) => true);
    expect(tree.root.fileCount, 6000);
    expect(tree.root.find('pkg3/src')!.files, hasLength(600));
    expect(tree.blobs['pkg3/src/file_3.dart'], '3'.padLeft(40, '0'));
    expect(tree.complete, isTrue);
  });
}
