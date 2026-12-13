import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

Future<void> storeVersion(
  LibraryRepository library,
  String commit,
  Map<String, (String, String)> files,
) async {
  await library.saveSnapshot(
    metadata: sampleMetadata,
    head: RepoHead(commitSha: commit, treeSha: 'tree$commit'),
    entries: [
      for (final MapEntry(:key, :value) in files.entries)
        TreeEntry(
          path: key,
          type: TreeEntryType.blob,
          mode: '100644',
          sha: value.$1,
          size: value.$2.length,
        ),
    ],
    complete: true,
  );
  await library.saveSources(42, [
    for (final MapEntry(:key, :value) in files.entries)
      DownloadedSource(key, value.$1, value.$2),
  ]);
  await library.activate(42, commit);
}

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  late CardRepository cards;
  final clock = FixedClock(DateTime.utc(2026, 5, 1, 8));

  setUp(() {
    db = memoryDatabase();
    library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
  });
  tearDown(() => db.close());

  test(
    'sync creates cards and keeps schedules of moved, unchanged code',
    () async {
      await storeVersion(library, 'c1', {'app.py': ('b1', pythonSample)});
      final first = await cards.syncProject(42);
      expect(first.added, greaterThan(3));
      final all = await cards.watchProjectCards(42).first;
      final target = all.firstWhere((c) => c.kind == 'recall');
      await (db.update(
        db.cards,
      )..where((c) => c.cardId.equals(target.cardId))).write(
        CardsCompanion(
          status: const Value('active'),
          step: const Value(2),
          reps: const Value(3),
          dueUtc: Value(DateTime.utc(2026, 5, 10)),
        ),
      );

      // New version: two lines inserted at the top, nothing else changed.
      await storeVersion(library, 'c2', {
        'app.py': ('b2', '# moved\n\n$pythonSample'),
      });
      final second = await cards.syncProject(42);
      expect(second.added, 0);
      expect(second.archived, 0);
      final moved = await cards.card(target.cardId);
      expect(moved!.startLine, target.startLine + 2);
      expect(moved.commitSha, 'c2');
      expect(moved.step, 2, reason: 'schedule kept');
      expect(moved.dueUtc!.toUtc(), DateTime.utc(2026, 5, 10));
    },
  );

  test(
    'changed code archives the old card and adds a new one to learn',
    () async {
      await storeVersion(library, 'c1', {'app.py': ('b1', pythonSample)});
      await cards.syncProject(42);
      final before = await cards.watchProjectCards(42).first;
      final changed = pythonSample.replaceFirst(
        'return due < today',
        'return due <= today',
      );
      await storeVersion(library, 'c2', {'app.py': ('b2', changed)});
      final result = await cards.syncProject(42);
      expect(result.archived, greaterThan(0));
      expect(result.added, greaterThan(0));
      final after = await cards.watchProjectCards(42).first;
      final archived = before.where(
        (c) => !after.any((a) => a.cardId == c.cardId),
      );
      expect(archived, isNotEmpty);
      for (final c in archived) {
        expect((await cards.card(c.cardId))!.status, 'archived');
      }
    },
  );

  test('a loaded card carries its fragment and stays offline', () async {
    await storeVersion(library, 'c1', {'README.md': ('b1', markdownSample)});
    await cards.syncProject(42);
    final card = (await cards.watchProjectCards(42).first).first;
    final loaded = await cards.load(card.cardId);
    expect(loaded, isNotNull);
    expect(loaded!.fragment.first, startsWith('#'));
    expect(loaded.repository.name, 'sample.app');
  });

  test('manual selections add cards that survive a resync', () async {
    await storeVersion(library, 'c1', {'NOTES': ('b1', plainSample)});
    await cards.syncProject(42);
    final count = await cards.addManualCards(
      repoId: 42,
      path: 'NOTES',
      startLine: 2,
      endLine: 4,
    );
    expect(count, greaterThan(0));
    final total = (await cards.watchProjectCards(42).first).length;
    await cards.syncProject(42);
    expect((await cards.watchProjectCards(42).first).length, total);
  });
}
