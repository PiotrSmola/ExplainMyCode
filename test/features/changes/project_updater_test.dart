import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/changes/application/project_updater.dart';
import 'package:explain_my_code/features/projects/application/project_importer.dart';
import 'package:explain_my_code/features/projects/application/tree_browser.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  late CardRepository cards;
  late FakeRepoSource source;
  late ProjectUpdater updater;
  final clock = FixedClock(DateTime.utc(2026, 7, 1, 10));

  setUp(() async {
    db = memoryDatabase();
    library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
    source = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'app.py': pythonSample, 'README.md': markdownSample},
      headSha: 'a' * 40,
      treeSha: 't' * 40,
    );
    updater = ProjectUpdater(source, library, cards);
    final importer = ProjectImporter(
      source,
      library,
      afterImport: (repoId, _) => cards.syncProject(repoId).then((_) {}),
    );
    final head = (await source.head(sampleRepo))!;
    final browser = TreeBrowser(source, sampleRepo, head);
    await browser.load();
    await importer.importFiles(
      metadata: sampleMetadata,
      browser: browser,
      files: browser.classifiedFiles(),
    );
  });
  tearDown(() => db.close());

  void newVersion(Map<String, String> files) {
    source
      ..files = files
      ..headSha = 'b' * 40
      ..treeSha = 'u' * 40;
  }

  test('same commit is up to date and downloads nothing', () async {
    source.calls.clear();
    final r = await updater.update(42);
    expect(r.state, UpdateState.upToDate);
    expect(source.calls.where((c) => c.startsWith('blob')), isEmpty);
  });

  test(
    'a new commit downloads only changed files and adds change cards',
    () async {
      final readmeCard = (await cards.watchProjectCards(42).first).firstWhere(
        (c) => c.path == 'README.md',
      );
      await (db.update(db.cards)
            ..where((c) => c.cardId.equals(readmeCard.cardId)))
          .write(const CardsCompanion(status: Value('active'), step: Value(2)));
      final changed = pythonSample.replaceFirst(
        'return due < today',
        'return due <= today',
      );
      newVersion({'app.py': changed, 'README.md': markdownSample});
      source.calls.clear();

      final r = await updater.update(42);
      expect(r.state, UpdateState.updated);
      expect(r.changedFiles, 1);
      expect(r.changeCards, greaterThan(0));
      expect(
        source.calls.where((c) => c.startsWith('blob')),
        hasLength(1),
        reason: 'README.md did not change',
      );
      final repo = (await library.repository(42))!;
      expect(repo.activeCommit, 'b' * 40);
      final kept = (await cards.card(readmeCard.cardId))!;
      expect(kept.step, 2);
      expect(kept.commitSha, 'b' * 40);
      final all = await cards.watchProjectCards(42).first;
      final change = all.where((c) => c.kind == 'change').toList();
      expect(change, isNotEmpty);
      expect(change.first.path, 'app.py');

      // Resync keeps the change cards while the text is the same.
      await cards.syncProject(42);
      expect(
        (await cards.watchProjectCards(42).first).where(
          (c) => c.kind == 'change',
        ),
        hasLength(change.length),
      );
      expect(await library.snapshots(42), hasLength(2));
    },
  );

  test('a failed download keeps the previous version active', () async {
    newVersion({
      'app.py': '$pythonSample\n# more\n',
      'README.md': markdownSample,
    });
    source.blobError = const RepoSourceException(RepoErrorKind.rateLimited);
    final r = await updater.update(42);
    expect(r.state, UpdateState.partial);
    expect(r.missingFiles, 1);
    expect(r.stoppedBy?.kind, RepoErrorKind.rateLimited);
    expect((await library.repository(42))!.activeCommit, 'a' * 40);

    source.blobError = null;
    final retry = await updater.update(42);
    expect(retry.state, UpdateState.updated);
  });

  test('a removed studied file is reported and its cards archived', () async {
    newVersion({'README.md': markdownSample});
    final r = await updater.update(42);
    expect(r.state, UpdateState.updated);
    expect(r.removedFiles, 1);
    final active = await cards.watchProjectCards(42).first;
    expect(active.where((c) => c.path == 'app.py'), isEmpty);
  });

  test('a link that now leads to another repository changes nothing', () async {
    final cardsBefore = await cards.watchProjectCards(42).first;
    // The repository was deleted and its name taken again: GitHub answers
    // for the same owner/name with another id and another history.
    final other = FakeRepoSource(
      metadata: {
        sampleRepo: const RepoMetadata(
          id: 4242,
          owner: 'octo-org',
          name: 'sample.app',
          defaultBranch: 'main',
        ),
      },
      files: {'app.py': 'print("another project")\n'},
      headSha: 'b' * 40,
      treeSha: 'u' * 40,
    );

    final r = await ProjectUpdater(other, library, cards).update(42);

    expect(r.state, UpdateState.otherRepository);
    expect(other.calls, ['metadata octo-org/sample.app']);
    final repos = await db.select(db.repositories).get();
    expect(repos.map((r) => r.repoId), [42]);
    expect(repos.single.activeCommit, 'a' * 40);
    expect(await library.snapshots(42), hasLength(1));
    expect(await library.entries(42, 'b' * 40), isEmpty);
    expect(
      await cards.watchProjectCards(42).first,
      hasLength(cardsBefore.length),
    );
  });

  test('metadata errors are passed on', () async {
    source.error = const RepoSourceException(RepoErrorKind.network);
    expect(updater.update(42), throwsA(isA<RepoSourceException>()));
    expect(RepoHead, isNotNull);
  });
}
