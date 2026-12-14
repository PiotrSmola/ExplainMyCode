import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/changes/application/project_updater.dart';
import 'package:explain_my_code/features/projects/application/project_importer.dart';
import 'package:explain_my_code/features/projects/application/tree_browser.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  late CardRepository cards;
  late _Source source;
  late ProjectUpdater updater;
  final clock = FixedClock(DateTime.utc(2026, 7, 1, 10));

  setUp(() async {
    db = memoryDatabase();
    library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
    source = _Source(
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

  Future<List<StudyCard>> cardsOf(String path) async => [
    for (final c in await cards.watchProjectCards(42).first)
      if (c.path == path) c,
  ];

  test('a studied file that grows past the size limit is set aside', () async {
    final huge = 'x = 1\n' * 50000;
    newVersion({'app.py': huge, 'README.md': markdownSample});
    // The real client refuses such a blob.
    source.refused[FakeRepoSource.shaFor(huge)] = RepoErrorKind.tooLarge;
    source.calls.clear();

    final r = await updater.update(42);

    expect(r.state, UpdateState.updated);
    expect(r.unstudyableFiles, 1);
    expect(r.missingFiles, 0);
    expect(
      source.calls.where((c) => c.startsWith('blob')),
      isEmpty,
      reason: 'the tree already says that the file is too large',
    );
    expect((await library.repository(42))!.activeCommit, 'b' * 40);
    expect(await cardsOf('app.py'), isEmpty);
    expect(await cardsOf('README.md'), isNotEmpty);

    // Later commits are applied as usual.
    source
      ..files = {'app.py': huge, 'README.md': '$markdownSample\nMore.\n'}
      ..headSha = 'c' * 40
      ..treeSha = 'v' * 40;
    final next = await updater.update(42);
    expect(next.state, UpdateState.updated);
    expect(next.unstudyableFiles, 0);
  });

  test('a studied file that is no longer text is set aside', () async {
    newVersion({'app.py': '\n', 'README.md': markdownSample});

    final r = await updater.update(42);

    expect(r.state, UpdateState.updated);
    expect(r.unstudyableFiles, 1);
    expect((await library.repository(42))!.activeCommit, 'b' * 40);
    expect(await cardsOf('app.py'), isEmpty);
    final archived = await (db.select(
      db.cards,
    )..where((c) => c.path.equals('app.py'))).get();
    expect(archived.map((c) => c.status).toSet(), {'archived'});
  });

  test('a blob refused as too large is set aside', () async {
    final changed = '$markdownSample\nMore docs.\n';
    newVersion({'app.py': pythonSample, 'README.md': changed});
    source.refused[FakeRepoSource.shaFor(changed)] = RepoErrorKind.tooLarge;

    final r = await updater.update(42);

    expect(r.state, UpdateState.updated);
    expect(r.unstudyableFiles, 1);
    expect(r.missingFiles, 0);
    expect(await cardsOf('README.md'), isEmpty);
    expect(await cardsOf('app.py'), isNotEmpty);
  });

  test('a blob that is not found keeps the previous version', () async {
    // The repository is made private or deleted after its tree was listed,
    // so GitHub answers every blob request with 404.
    final app = '$pythonSample\n# more\n';
    final readme = '$markdownSample\nMore docs.\n';
    newVersion({'app.py': app, 'README.md': readme});
    source.refused
      ..[FakeRepoSource.shaFor(app)] = RepoErrorKind.notFound
      ..[FakeRepoSource.shaFor(readme)] = RepoErrorKind.notFound;
    final appCards = await cardsOf('app.py');
    final readmeCards = await cardsOf('README.md');
    source.calls.clear();

    final r = await updater.update(42);

    expect(r.state, UpdateState.partial);
    expect(r.missingFiles, 2);
    expect(r.unstudyableFiles, 0);
    expect(r.stoppedBy?.kind, RepoErrorKind.notFound);
    expect(
      source.calls.where((c) => c.startsWith('blob')),
      hasLength(1),
      reason: 'the other blob would not be found either',
    );
    expect((await library.repository(42))!.activeCommit, 'a' * 40);
    expect(await cardsOf('app.py'), hasLength(appCards.length));
    expect(await cardsOf('README.md'), hasLength(readmeCards.length));

    // The next check tries again instead of reporting the newest version.
    source.refused.clear();
    final retry = await updater.update(42);
    expect(retry.state, UpdateState.updated);
    expect(retry.changedFiles, 2);
    expect(retry.unstudyableFiles, 0);
    expect((await library.repository(42))!.activeCommit, 'b' * 40);
    expect(await cardsOf('app.py'), isNotEmpty);
    expect(await cardsOf('README.md'), isNotEmpty);
  });

  test('a server error still keeps the previous version', () async {
    final changed = '$pythonSample\n# more\n';
    newVersion({'app.py': changed, 'README.md': markdownSample});
    source.refused[FakeRepoSource.shaFor(changed)] = RepoErrorKind.server;
    final before = await cardsOf('app.py');

    final r = await updater.update(42);

    expect(r.state, UpdateState.partial);
    expect(r.missingFiles, 1);
    expect(r.unstudyableFiles, 0);
    expect((await library.repository(42))!.activeCommit, 'a' * 40);
    expect(await cardsOf('app.py'), hasLength(before.length));
  });

  group('stored versions', () {
    void commit(String sha, String appText) {
      source
        ..files = {'app.py': appText, 'README.md': markdownSample}
        ..headSha = sha * 40
        ..treeSha = 't$sha'.padRight(40, '0');
    }

    Future<List<String>> stored() async => [
      for (final s in await library.snapshots(42)) s.commitSha[0],
    ];

    test('an update keeps only the version it came from', () async {
      clock.advance(const Duration(minutes: 1));
      commit('b', '$pythonSample\n# b\n');
      expect((await updater.update(42)).state, UpdateState.updated);
      expect(await stored(), ['b', 'a']);

      clock.advance(const Duration(minutes: 1));
      commit('c', '$pythonSample\n# c\n');
      final r = await updater.update(42);
      expect(r.state, UpdateState.updated);
      expect(await stored(), ['c', 'b']);
      expect(await library.entries(42, 'a' * 40), isEmpty);
      expect(await library.entries(42, 'b' * 40), isNotEmpty);
    });

    test('failed attempts do not pile up', () async {
      source.blobError = const RepoSourceException(RepoErrorKind.rateLimited);
      for (final sha in ['b', 'c', 'd']) {
        clock.advance(const Duration(minutes: 1));
        commit(sha, '$pythonSample\n# $sha\n');
        expect((await updater.update(42)).state, UpdateState.partial);
        expect(await stored(), [sha, 'a']);
      }
      expect(await library.entries(42, 'b' * 40), isEmpty);
      expect(await library.entries(42, 'c' * 40), isEmpty);

      source.blobError = null;
      clock.advance(const Duration(minutes: 1));
      expect((await updater.update(42)).state, UpdateState.updated);
      expect(await stored(), ['d', 'a']);
    });

    test('a failed attempt keeps the versions studied before', () async {
      clock.advance(const Duration(minutes: 1));
      commit('b', '$pythonSample\n# b\n');
      expect((await updater.update(42)).state, UpdateState.updated);

      source.blobError = const RepoSourceException(RepoErrorKind.network);
      for (final sha in ['c', 'd']) {
        clock.advance(const Duration(minutes: 1));
        commit(sha, '$pythonSample\n# $sha\n');
        expect((await updater.update(42)).state, UpdateState.partial);
        expect(await stored(), [sha, 'b', 'a']);
      }
      expect((await library.repository(42))!.activeCommit, 'b' * 40);
    });
  });

  group('an unfinished session', () {
    late SessionRepository sessions;

    setUp(() => sessions = SessionRepository(db, clock: clock));

    /// Stores a session as if it was started before the update.
    Future<String> startWith(List<String> queue) async {
      await db
          .into(db.sessions)
          .insert(
            SessionsCompanion.insert(
              sessionId: 's1',
              repoId: const Value(42),
              mode: 'study',
              queue: jsonEncode(queue),
              status: 'active',
              startedAtUtc: clock.now(),
            ),
          );
      return 's1';
    }

    const rewritten = 'def other():\n    return 1\n';

    test('loses the cards the update archived', () async {
      final app = [for (final c in await cardsOf('app.py')) c.cardId];
      final readme = [for (final c in await cardsOf('README.md')) c.cardId];
      final id = await startWith([app[0], readme[0], app[1], readme[1]]);
      expect(await sessions.answer(id, 0, Outcome.good), isTrue);

      newVersion({'app.py': rewritten, 'README.md': markdownSample});
      expect((await updater.update(42)).state, UpdateState.updated);

      final session = (await sessions.session(id))!;
      expect(session.row.status, 'active');
      expect(session.queue, [app[0], readme[0], readme[1]]);
      expect(session.currentCardId, readme[0]);
    });

    test('with nothing left is abandoned', () async {
      final app = [for (final c in await cardsOf('app.py')) c.cardId];
      final id = await startWith(app.take(3).toList());

      newVersion({'app.py': rewritten, 'README.md': markdownSample});
      expect((await updater.update(42)).state, UpdateState.updated);

      expect((await sessions.session(id))!.row.status, 'abandoned');
      expect(await sessions.watchActive().first, isNull);
      // Even if it is answered, an archived card stays archived.
      expect(await sessions.answer(id, 0, Outcome.good), isFalse);
      final card = (await cards.card(app[0]))!;
      expect(card.status, 'archived');
    });
  });

  test('metadata errors are passed on', () async {
    source.error = const RepoSourceException(RepoErrorKind.network);
    expect(updater.update(42), throwsA(isA<RepoSourceException>()));
    expect(RepoHead, isNotNull);
  });
}

/// Answers like the real client for the blobs it is told to refuse.
class _Source extends FakeRepoSource {
  _Source({super.metadata, super.files, super.headSha, super.treeSha});

  /// Blob SHA → the error the server answers with.
  final refused = <String, RepoErrorKind>{};

  @override
  Future<List<int>> blob(
    RepoRef ref,
    String blobSha, {
    CancelToken? cancel,
  }) async {
    final kind = refused[blobSha];
    if (kind == null) return super.blob(ref, blobSha, cancel: cancel);
    calls.add('blob $blobSha');
    throw RepoSourceException(kind);
  }
}
