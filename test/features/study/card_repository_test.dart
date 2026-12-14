import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/background.dart';
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:explain_my_code/features/study/domain/fragments.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:explain_my_code/features/demo/sample_project.dart' as example;

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'card_generation_test.dart' show functionsFile;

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

  test('identical code in one file is counted once', () async {
    const block =
        'def area(width, height):\n'
        '    total = width * height\n'
        '    if total < 0:\n'
        '        raise ValueError("negative")\n'
        '    return total\n';
    await storeVersion(library, 'c1', {'app.py': ('b1', '$block\n\n$block')});
    final result = await cards.syncProject(42);
    final stored = await db.select(db.cards).get();
    expect(stored, isNotEmpty);
    expect(result.added, stored.length);
  });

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
    final result = await cards.addManualCards(
      repoId: 42,
      path: 'NOTES',
      startLine: 2,
      endLine: 4,
    );
    expect(result.created, greaterThan(0));
    final total = (await cards.watchProjectCards(42).first).length;
    await cards.syncProject(42);
    expect((await cards.watchProjectCards(42).first).length, total);
  });

  test('a selection that already has cards adds and changes nothing', () async {
    const path = 'lib/shopping_list.dart';
    await storeVersion(library, 'c1', {
      path: ('b1', example.sampleFiles[path]!.trimLeft()),
    });
    await cards.syncProject(42);
    Future<Map<String, (String, String)>> stored() async => {
      for (final c in await db.select(db.cards).get())
        c.cardId: (c.payload, c.status),
    };
    final before = await stored();

    // Lines 7–13 hold the add method, which has automatic cards.
    final again = await cards.addManualCards(
      repoId: 42,
      path: path,
      startLine: 7,
      endLine: 13,
    );
    expect(again.created, 0);
    expect(again.existing, greaterThan(0));
    expect(await stored(), before);

    // Only an archived card for the same text comes back.
    final target = (await db.select(db.cards).get()).firstWhere(
      (c) => c.startLine == 7 && c.endLine == 13,
    );
    await cards.setStatus(target.cardId, 'archived');
    final revived = await cards.addManualCards(
      repoId: 42,
      path: path,
      startLine: 7,
      endLine: 13,
    );
    expect(revived.created, 1);
    expect(revived.existing, again.existing - 1);
    expect((await cards.card(target.cardId))!.status, 'new');

    final fresh = await cards.addManualCards(
      repoId: 42,
      path: path,
      startLine: 2,
      endLine: 5,
    );
    expect(fresh.created, greaterThan(0));
    expect(fresh.existing, 0);
    expect((await stored()).length, before.length + fresh.created);
  });

  group('large inputs', () {
    final big = functionsFile(300);
    Set<String> expectedIds(String path, String text) => {
      for (final d in const CardGenerator().generate(
        SourceFile(
          path: path,
          language: detectLanguage(path),
          lines: splitLines(text),
        ),
        repoId: 42,
      ))
        d.cardId,
    };

    test('only large files are generated with the background runner', () async {
      var background = 0;
      Future<R> recording<R>(R Function() task) async {
        background++;
        return task();
      }

      cards = CardRepository(db, library, clock: clock, runner: recording);
      expect(big.length, greaterThan(CardRepository.backgroundChars));
      await storeVersion(library, 'c1', {
        'lib/big.dart': ('b1', big),
        'app.py': ('b2', pythonSample),
      });
      final result = await cards.syncProject(42);
      expect(background, 1, reason: 'the small file is generated at once');
      final stored = await cards.watchProjectCards(42).first;
      expect({
        for (final c in stored)
          if (c.path == 'lib/big.dart') c.cardId,
      }, expectedIds('lib/big.dart', big));
      expect(result.added, stored.length);
    });

    test('cards made while the project was deleted are not stored', () async {
      final started = Completer<void>();
      final release = Completer<void>();
      Future<R> slow<R>(R Function() task) async {
        started.complete();
        await release.future;
        return task();
      }

      cards = CardRepository(db, library, clock: clock, runner: slow);
      await storeVersion(library, 'c1', {'lib/big.dart': ('b1', big)});
      final sync = cards.syncProject(42);
      await started.future;
      await library.deleteProject(42);
      release.complete();
      expect((await sync).added, 0);
      expect(await db.select(db.cards).get(), isEmpty);
    });

    test('syncs of one project run one after another', () async {
      final release = Completer<void>();
      final events = <String>[];
      var runs = 0;
      Future<R> slowFirst<R>(R Function() task) async {
        final run = ++runs;
        events.add('start $run');
        if (run == 1) await release.future;
        events.add('end $run');
        return task();
      }

      cards = CardRepository(db, library, clock: clock, runner: slowFirst);
      await storeVersion(library, 'c1', {'lib/big.dart': ('b1', big)});
      final first = cards.syncProject(42);
      final second = cards.syncProject(42);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      release.complete();
      final results = await Future.wait([first, second]);
      expect(events, ['start 1', 'end 1', 'start 2', 'end 2']);
      expect(results.first.added, greaterThan(0));
      expect(results.last.added, 0);
    });

    test('the default runner generates in another isolate', () async {
      var background = 0;
      Future<R> isolate<R>(R Function() task) {
        background++;
        return runInIsolate(task);
      }

      cards = CardRepository(db, library, clock: clock, runner: isolate);
      await storeVersion(library, 'c1', {'lib/big.dart': ('b1', big)});
      await cards.syncProject(42);
      expect(background, 1);
      expect({
        for (final c in await cards.watchProjectCards(42).first) c.cardId,
      }, expectedIds('lib/big.dart', big));
      // A resync keeps every card and has nothing to write.
      final writes = <Set<TableUpdate>>[];
      final sub = db
          .tableUpdates(TableUpdateQuery.onTable(db.cards))
          .listen(writes.add);
      final again = await cards.syncProject(42);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect((again.added, again.kept, again.archived), (0, 902, 0));
      expect(writes, isEmpty);
      expect(background, 2);
    });

    test(
      'a large diff for change cards runs with the background runner',
      () async {
        var background = 0;
        Future<R> recording<R>(R Function() task) async {
          background++;
          return task();
        }

        cards = CardRepository(db, library, clock: clock, runner: recording);
        final before = [for (var i = 0; i < 600; i++) 'value_$i = $i'];
        final after = [for (var i = 0; i < 600; i++) 'other_$i = ${i * 7}'];
        await storeVersion(library, 'c1', {
          'big.py': ('b1', before.join('\n')),
          'app.py': ('b2', pythonSample),
        });
        await storeVersion(library, 'c2', {
          'big.py': ('b3', after.join('\n')),
          'app.py': (
            'b4',
            pythonSample.replaceFirst(
              'return due < today',
              'return due <= today',
            ),
          ),
        });
        final added = await cards.addChangeCards(42, 'c1', 'c2');
        expect(background, 1, reason: 'the one-line change is diffed at once');
        expect(
          added,
          1,
          reason: 'the whole-file rewrite is too large for a card',
        );
      },
    );
  });
}
