import 'package:explain_my_code/core/clock.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/application/project_importer.dart';
import 'package:explain_my_code/features/projects/application/tree_browser.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/source/domain/file_filter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

const head1 = RepoHead(commitSha: 'c1c1c1c1', treeSha: 't1t1t1t1');

TreeEntry entry(String path, String sha, {int size = 10}) => TreeEntry(
  path: path,
  type: TreeEntryType.blob,
  mode: '100644',
  sha: sha,
  size: size,
);

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  final clock = FixedClock(DateTime.utc(2026, 3, 1, 9));

  setUp(() {
    db = memoryDatabase();
    library = LibraryRepository(db, clock: clock);
  });
  tearDown(() => db.close());

  test('schema version 1 creates every table', () async {
    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    expect(
      names,
      containsAll([
        'repositories',
        'snapshots',
        'entries',
        'sources',
        'study_files',
        'cards',
        'reviews',
        'sessions',
        'notes',
        'recordings',
        'preferences',
      ]),
    );
    expect(db.schemaVersion, 1);
  });

  test('snapshot, sources and activation build the offline library', () async {
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [
        entry('src/a.py', 'blobA', size: 5),
        entry('README.md', 'blobR'),
      ],
      complete: true,
    );
    expect((await library.repository(42))!.activeCommit, isNull);
    await library.saveSources(42, [
      const DownloadedSource('src/a.py', 'blobA', 'x = 1'),
    ]);
    await library.activate(42, head1.commitSha);

    final files = await library.studyFiles(42);
    expect(files.single.path, 'src/a.py');
    expect(files.single.available, isTrue);
    expect(files.single.size, 5);
    expect(await library.sourceText(42, 'blobA'), 'x = 1');

    final projects = await library.watchProjects().first;
    expect(projects.single.fileCount, 1);
    expect(projects.single.repository.licenseSpdx, 'MIT');
  });

  test('deleting a project removes all of its rows', () async {
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [entry('a.py', 'b1')],
      complete: true,
    );
    await library.saveSources(42, [const DownloadedSource('a.py', 'b1', 'x')]);
    await db
        .into(db.cards)
        .insert(
          CardsCompanion.insert(
            cardId: 'card1',
            repoId: 42,
            commitSha: 'c1c1c1c1',
            path: 'a.py',
            blobSha: 'b1',
            startLine: 1,
            endLine: 4,
            kind: 'recall',
            fragmentHash: 'h',
            generatorVersion: 1,
            payload: '{}',
            createdAtUtc: clock.now(),
          ),
        );
    await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            cardId: 'card1',
            body: 'my note',
            createdAtUtc: clock.now(),
            updatedAtUtc: clock.now(),
          ),
        );
    await db
        .into(db.recordings)
        .insert(
          RecordingsCompanion.insert(
            cardId: const Value('card1'),
            relPath: 'rec/1.m4a',
            durationMs: 1000,
            createdAtUtc: clock.now(),
          ),
        );

    final recordings = await library.deleteProject(42);
    expect(recordings, ['rec/1.m4a']);
    for (final table in [
      'repositories',
      'snapshots',
      'entries',
      'sources',
      'study_files',
      'cards',
      'notes',
      'recordings',
    ]) {
      final count = await db
          .customSelect('SELECT COUNT(*) AS c FROM $table')
          .getSingle();
      expect(count.read<int>('c'), 0, reason: table);
    }
  });

  test('cache limit removes least recently used, unpinned sources', () async {
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [entry('a', 'b1'), entry('b', 'b2'), entry('c', 'b3')],
      complete: true,
    );
    for (final (path, sha) in [('a', 'b1'), ('b', 'b2'), ('c', 'b3')]) {
      await library.saveSources(42, [DownloadedSource(path, sha, 'x' * 100)]);
      clock.advance(const Duration(minutes: 1));
    }
    await library.activate(42, head1.commitSha);
    await library.setPinned(42, 'a', true);
    expect(await library.cacheBytes(), 300);

    final removed = await library.enforceCacheLimit(150, keepBlobs: {'b2'});
    expect(removed, 1);
    expect(await library.sourceText(42, 'b1'), isNotNull, reason: 'pinned');
    expect(await library.sourceText(42, 'b2'), isNotNull, reason: 'in use');
    expect(await library.sourceText(42, 'b3'), isNull);
  });

  test('an interrupted import keeps the previous active version', () async {
    final source = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'a.py': 'print(1)\n'},
    );
    final importer = ProjectImporter(source, library);
    final browser = TreeBrowser(source, sampleRepo, head1);
    await browser.load();
    final files = browser.classifiedFiles();
    await importer.importFiles(
      metadata: sampleMetadata,
      browser: browser,
      files: files,
    );
    expect((await library.repository(42))!.activeCommit, head1.commitSha);

    const head2 = RepoHead(commitSha: 'c2c2c2c2', treeSha: 't2t2t2t2');
    source.error = const RepoSourceException(RepoErrorKind.network);
    final browser2 = TreeBrowser(source, sampleRepo, head2);
    final result = await importer.importFiles(
      metadata: sampleMetadata,
      browser: browser2,
      files: [classifyEntry(entry('b.py', 'zz'))],
    );
    expect(result.savedCount, 0);
    expect(result.outcome.stoppedBy?.kind, RepoErrorKind.network);
    expect((await library.repository(42))!.activeCommit, head1.commitSha);
    expect(await library.snapshot(42, head2.commitSha), isNull);
  });

  test('adding files to a stored version keeps its commit details', () async {
    final source = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'a.py': 'print(1)\n', 'b.py': 'print(2)\n'},
    );
    final importer = ProjectImporter(source, library);
    final committed = DateTime.utc(2026, 2, 20, 8);
    final head = RepoHead(
      commitSha: head1.commitSha,
      treeSha: head1.treeSha,
      message: 'Initial commit',
      committedAt: committed,
    );
    final browser = TreeBrowser(source, sampleRepo, head);
    await browser.load();
    await importer.importFiles(
      metadata: sampleMetadata,
      browser: browser,
      files: browser.classifiedFiles().where((f) => f.path == 'a.py').toList(),
    );
    final fetched = (await library.snapshot(42, head1.commitSha))!.fetchedAtUtc;

    // A newer version is stored, but the earlier one stays active.
    clock.advance(const Duration(hours: 1));
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: const RepoHead(commitSha: 'c2c2c2c2', treeSha: 't2t2t2t2'),
      entries: [entry('a.py', 'blobA2')],
      complete: true,
    );

    // "Add files" knows only the commit and tree SHA of the active version.
    clock.advance(const Duration(days: 2));
    final again = TreeBrowser(source, sampleRepo, head1);
    await again.load();
    await importer.importFiles(
      metadata: sampleMetadata,
      browser: again,
      files: again.classifiedFiles().where((f) => f.path == 'b.py').toList(),
    );

    final stored = (await library.snapshot(42, head1.commitSha))!;
    expect(stored.message, 'Initial commit');
    expect(stored.committedAtUtc?.toUtc(), committed);
    expect(stored.fetchedAtUtc, fetched);
    expect((await library.snapshots(42)).map((s) => s.commitSha), [
      'c2c2c2c2',
      head1.commitSha,
    ]);
    expect((await library.studyFiles(42)).map((f) => f.path), ['a.py', 'b.py']);
  });

  test('a complete version stays complete when saved again in part', () async {
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [entry('a.py', 'blobA')],
      complete: true,
    );
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [entry('lib/b.py', 'blobB')],
      complete: false,
    );
    expect((await library.snapshot(42, head1.commitSha))!.completeScope, true);
    expect(
      (await library.entries(42, head1.commitSha)).map((e) => e.path),
      unorderedEquals(['a.py', 'lib/b.py']),
    );
  });

  test('pruning keeps the active version and the ones asked for', () async {
    for (final (sha, blob) in [('c1', 'b1'), ('c2', 'b2'), ('c3', 'b3')]) {
      await library.saveSnapshot(
        metadata: sampleMetadata,
        head: RepoHead(commitSha: sha, treeSha: 't$sha'),
        entries: [entry('a.py', blob)],
        complete: true,
      );
      await library.saveSources(42, [DownloadedSource('a.py', blob, sha)]);
      clock.advance(const Duration(minutes: 1));
    }
    await library.activate(42, 'c2');

    await library.pruneVersions(42, keep: {'c3'});

    expect(
      (await library.snapshots(42)).map((s) => s.commitSha),
      unorderedEquals(['c2', 'c3']),
    );
    expect(await library.entries(42, 'c1'), isEmpty);
    expect(await library.entries(42, 'c2'), hasLength(1));
    expect(await library.sourceText(42, 'b1'), 'c1', reason: 'text stays');

    await library.pruneVersions(42);
    expect((await library.snapshots(42)).single.commitSha, 'c2');
  });

  test('stored text is counted in bytes', () async {
    await library.saveSnapshot(
      metadata: sampleMetadata,
      head: head1,
      entries: [entry('notes.md', 'blobN')],
      complete: true,
    );
    // 17 characters, 26 bytes in UTF-8.
    await library.saveSources(42, [
      const DownloadedSource('notes.md', 'blobN', 'zażółć gęślą jaźń'),
    ]);
    expect(await library.cacheBytes(), 26);
    // 8 characters, 24 bytes in UTF-8.
    await library.cacheSource(42, 'blobJ', '日本語のテキスト');
    expect(await library.cacheBytes(), 50);
  });

  test('preferences round trip', () async {
    await library.setPreference('theme', 'dark');
    expect(await library.preference('theme'), 'dark');
    await library.setPreference('theme', null);
    expect(await library.preference('theme'), isNull);
  });
}
