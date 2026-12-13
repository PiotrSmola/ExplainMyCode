import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/demo/sample_project.dart'
    show installSampleProject, sampleRepoId;
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

const webMetadata = RepoMetadata(
  id: 77,
  owner: 'octo-org',
  name: 'web.tools',
  defaultBranch: 'trunk',
  description: 'Synthetic repository without a main language',
);

Future<void> store(
  LibraryRepository library,
  RepoMetadata meta,
  String commit,
  Map<String, String> files,
) async {
  await library.saveSnapshot(
    metadata: meta,
    head: RepoHead(commitSha: commit, treeSha: 'tree$commit'),
    entries: [
      for (final MapEntry(:key, :value) in files.entries)
        TreeEntry(
          path: key,
          type: TreeEntryType.blob,
          mode: '100644',
          sha: FakeRepoSource.shaFor(value),
          size: value.length,
        ),
    ],
    complete: true,
  );
  await library.saveSources(meta.id, [
    for (final MapEntry(:key, :value) in files.entries)
      DownloadedSource(key, FakeRepoSource.shaFor(value), value),
  ]);
  await library.activate(meta.id, commit);
}

/// Two imported repositories and the example, as on a phone after a while.
Future<void> fillLibrary(AppDatabase db, Clock clock) async {
  final library = LibraryRepository(db, clock: clock);
  final cards = CardRepository(db, library, clock: clock);
  await store(library, sampleMetadata, 'a' * 40, {
    'app.py': pythonSample,
    'README.md': markdownSample,
  });
  await store(library, webMetadata, 'b' * 40, {
    'src/a.js': jsSample,
    'lib/shelf.dart': dartSample,
    'NOTES': plainSample,
    'config.yaml': yamlSample,
    // The same text as in the other repository.
    'README.md': markdownSample,
  });
  await cards.syncProject(sampleMetadata.id);
  await cards.syncProject(webMetadata.id);
  await installSampleProject(library, cards);
}

void main() {
  final clock = FixedClock(DateTime.utc(2026, 6, 1, 8));

  test('projects stay separate: cards, sessions and deletion', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    await fillLibrary(db, clock);
    final library = LibraryRepository(db, clock: clock);
    final sessions = SessionRepository(db, clock: clock);

    final all = await db.select(db.cards).get();
    Set<String> pathsOf(int repoId) => {
      for (final c in all)
        if (c.repoId == repoId) c.path,
    };
    expect(pathsOf(42), {'app.py', 'README.md'});
    expect(pathsOf(77), containsAll(['src/a.js', 'lib/shelf.dart', 'NOTES']));
    expect(pathsOf(sampleRepoId), isNotEmpty);
    // Identical files in two repositories give separate cards.
    final readmeCards = all.where((c) => c.path == 'README.md');
    expect(readmeCards.map((c) => c.repoId).toSet(), {42, 77});
    expect(
      readmeCards.map((c) => c.cardId).toSet(),
      hasLength(readmeCards.length),
    );

    final webSession = (await sessions.start(repoId: 77, size: 5))!;
    final queue = (await sessions.session(webSession))!.queue;
    final byId = {for (final c in all) c.cardId: c};
    expect(queue.every((id) => byId[id]!.repoId == 77), isTrue);
    await sessions.answer(webSession, 0, Outcome.good);
    await sessions.abandon(webSession);

    final pySession = (await sessions.start(repoId: 42, size: 2))!;
    await sessions.answer(pySession, 0, Outcome.easy);

    await library.deleteProject(42);
    final left = await db.select(db.cards).get();
    expect(left.where((c) => c.repoId == 42), isEmpty);
    final studied = left.firstWhere((c) => c.cardId == queue.first);
    expect(studied.step, 1);
    expect(studied.status, 'active');
    final reviews = await db.select(db.reviews).get();
    expect(reviews.map((r) => r.cardId), contains(queue.first));
    final candidates = await sessions.candidates();
    expect(candidates.map((c) => c.repoId).toSet(), {77, sampleRepoId});
  });

  testWidgets('the study tab offers each project', (tester) async {
    final db = memoryDatabase();
    await tester.runAsync(() => fillLibrary(db, clock));
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: clock,
    );
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    for (final id in [42, 77, sampleRepoId]) {
      expect(
        find.byKey(ValueKey('study-project-$id'), skipOffstage: false),
        findsOneWidget,
      );
    }
    await tearDownApp(tester, db);
  });
}
