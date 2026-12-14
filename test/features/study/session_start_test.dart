import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// Starting, continuing and ending sessions.
void main() {
  late AppDatabase db;

  Future<void> openApp(WidgetTester tester) async {
    db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: FixedClock(DateTime(2026, 6, 1, 18)),
    );
  }

  /// Opens the built-in example from the study tab, which shows its
  /// project screen.
  Future<void> openExample(WidgetTester tester) async {
    await openApp(tester);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-try-example')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
  }

  Future<List<Session>> sessions() => (db.select(
    db.sessions,
  )..orderBy([(s) => OrderingTerm.asc(s.startedAtUtc)])).get();

  Future<void> doubleTap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)), warnIfMissed: false);
    await tester.pumpAndSettle();
  }

  Future<void> rateCard(WidgetTester tester, [String grade = 'good']) async {
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('grade-$grade')));
    await tester.pumpAndSettle();
  }

  group('a double tap opens one screen', () {
    testWidgets('study this project', (tester) async {
      await openExample(tester);
      await doubleTap(tester, 'study-project');
      expect(await sessions(), hasLength(1));
      expect(find.text('Card 1 of 5'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
      expect(find.text('Session complete'), findsNothing);
      await tearDownApp(tester, db);
    });

    testWidgets('start a session and practice interview', (tester) async {
      await openExample(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final key in ['start-session', 'start-interview']) {
        await doubleTap(tester, key);
        expect(find.textContaining(' 1 of 5'), findsOneWidget);
        // Only the session opened last is left unfinished.
        final all = await sessions();
        expect(all.where((s) => s.status == 'active'), hasLength(1));
        await tester.tap(find.byKey(const ValueKey('session-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('end-session')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('confirm-end-session')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('start-session')), findsOneWidget);
      }
      expect(await sessions(), hasLength(2));
      await tearDownApp(tester, db);
    });

    testWidgets('try the built-in example', (tester) async {
      await openApp(tester);
      await doubleTap(tester, 'try-example');
      expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('study-project')), findsNothing);
      expect(find.byKey(const ValueKey('try-example')), findsOneWidget);
      await tearDownApp(tester, db);
    });

    testWidgets('another session after an interview is an interview', (
      tester,
    ) async {
      await openExample(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-interview')));
      await tester.pumpAndSettle();
      while (find.text('Session complete').evaluate().isEmpty) {
        await rateCard(tester);
      }
      await doubleTap(tester, 'another-session');
      expect(find.textContaining('Question 1 of'), findsOneWidget);
      final all = await sessions();
      expect(all, hasLength(2));
      expect(all.last.mode, 'interview');
      // The summary was replaced: Back leads to the study tab.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resume-session')), findsOneWidget);
      await tearDownApp(tester, db);
    });
  });

  testWidgets('an unfinished session is not given up without asking', (
    tester,
  ) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await rateCard(tester);
    expect(find.text('Card 2 of 5'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'You have an unfinished session (card 2 of 5). '
        'Ratings you gave are kept.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('continue-unfinished')));
    await tester.pumpAndSettle();
    expect(find.text('Card 2 of 5'), findsOneWidget);
    expect(await sessions(), hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Dismissing the question changes nothing.
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
    expect(await sessions(), hasLength(1));

    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-new-session')));
    await tester.pumpAndSettle();
    expect(find.text('Card 1 of 5'), findsOneWidget);
    final all = await sessions();
    expect([for (final s in all) s.status], ['abandoned', 'active']);
    expect(await db.select(db.reviews).get(), hasLength(1));
    await tearDownApp(tester, db);
  });

  testWidgets('ending a session asks first and shows no summary', (
    tester,
  ) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('session-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('end-session')));
    await tester.pumpAndSettle();
    expect(find.text('End this session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Card 1 of 5'), findsOneWidget);
    expect((await sessions()).single.status, 'active');

    await tester.tap(find.byKey(const ValueKey('session-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('end-session')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-end-session')));
    // The card stays on screen while it closes.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Session complete'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
    expect((await sessions()).single.status, 'abandoned');
    await tearDownApp(tester, db);
  });

  testWidgets('the study tab asks before ending the unfinished session', (
    tester,
  ) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('abandon-session')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-session')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('abandon-session')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-end-session')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-session')), findsNothing);
    expect((await sessions()).single.status, 'abandoned');
    await tearDownApp(tester, db);
  });

  testWidgets('a deleted project leaves no unfinished session behind', (
    tester,
  ) async {
    await openExample(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // A session of all projects, left unfinished.
    await tester.tap(find.byKey(const ValueKey('start-session')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-session')), findsOneWidget);
    expect((await sessions()).single.repoId, isNull);

    await tester.tap(find.byKey(const ValueKey('tab-projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project--1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete project and local data'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-session')), findsNothing);
    expect((await sessions()).single.status, 'abandoned');
    await tearDownApp(tester, db);
  });

  testWidgets('a session ended elsewhere closes its screen', (tester) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => db
          .update(db.sessions)
          .write(const SessionsCompanion(status: Value('abandoned'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Session complete'), findsNothing);
    expect(find.byKey(const ValueKey('study-project')), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('reporting a card can be undone', (tester) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    final cardId = (await db.select(db.sessions).getSingle()).queue;
    await tester.tap(find.byKey(const ValueKey('session-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flag')));
    await tester.pumpAndSettle();
    expect(find.text('Card 2 of 5'), findsOneWidget);
    expect(await db.select(db.reviews).get(), hasLength(1));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Card 1 of 5'), findsOneWidget);
    expect(await db.select(db.reviews).get(), isEmpty);
    final flagged = await (db.select(
      db.cards,
    )..where((c) => c.status.equals('flagged'))).get();
    expect(flagged, isEmpty, reason: 'card of $cardId is back');
    await tearDownApp(tester, db);
  });

  testWidgets('the note button shows a saved note', (tester) async {
    await openExample(tester);
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Note'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('note')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('note-field')), 'Guard');
    await tester.tap(find.byKey(const ValueKey('save-note')));
    await tester.pumpAndSettle();
    expect(find.text('Note saved.'), findsOneWidget);
    expect(find.byTooltip('Edit note'), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('note')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('note-field')), '');
    await tester.tap(find.byKey(const ValueKey('save-note')));
    await tester.pumpAndSettle();
    expect(find.text('Note deleted.'), findsOneWidget);
    expect(find.byTooltip('Note'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('a card rated again comes back with its new hints', (
    tester,
  ) async {
    await openExample(tester);
    // One card is left to study, reviewed twice before and due now.
    final card = (await db.select(db.cards).get()).first;
    // One statement, as the screens listen to the table meanwhile.
    await db.customUpdate(
      "UPDATE cards SET status = CASE WHEN card_id = ? THEN 'active' "
      "ELSE 'archived' END, reps = 2, step = 2, due_utc = ?",
      variables: [
        Variable.withString(card.cardId),
        Variable.withDateTime(DateTime(2026, 6, 1, 12).toUtc()),
      ],
      updates: {db.cards},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    expect(find.text('in 14 days'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grade-again')));
    await tester.pumpAndSettle();
    expect(find.text('Card 2 of 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    expect(find.text('in 14 days'), findsNothing);
    expect(find.text('in 3 days'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('the study tab says why there is nothing to study', (
    tester,
  ) async {
    await openExample(tester);
    await tester.runAsync(
      () => db
          .update(db.cards)
          .write(
            CardsCompanion(
              status: const Value('active'),
              reps: const Value(1),
              dueUtc: Value(DateTime(2026, 6, 3).toUtc()),
            ),
          ),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('start-session')), findsNothing);
    expect(find.byKey(const ValueKey('start-interview')), findsNothing);
    expect(
      find.text(
        'Nothing to study right now. Add files to a project or come back '
        'when reviews are due.',
      ),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });
}
