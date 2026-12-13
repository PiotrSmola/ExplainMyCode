import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('offline example: session, restart, resume and progress', (
    tester,
  ) async {
    final db = memoryDatabase();
    final clock = FixedClock(DateTime(2026, 6, 1, 18));
    final offline = FakeRepoSource(
      error: const RepoSourceException(RepoErrorKind.network),
    );
    await pumpTestApp(tester, source: offline, db: db, clock: clock);

    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Add a public repository or open the built-in example to get cards.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Try the built-in example').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-project')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-project')));
    await tester.pumpAndSettle();
    expect(find.text('Card 1 of 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('grade-good')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    expect(find.text('in 3 days'), findsOneWidget);
    expect(find.text('tomorrow'), findsOneWidget);
    // Double tap stores one answer.
    await tester.tap(find.byKey(const ValueKey('grade-good')));
    await tester.tap(
      find.byKey(const ValueKey('grade-good')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('Card 2 of 5'), findsOneWidget);
    expect(await db.select(db.reviews).get(), hasLength(1));

    await tester.tap(find.byKey(const ValueKey('skip')));
    await tester.pumpAndSettle();
    expect(find.text('Card 3 of 5'), findsOneWidget);

    // Restart the app in the middle of the session.
    await pumpTestApp(tester, source: offline, db: db, clock: clock);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(find.text('Unfinished session: card 3 of 5'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('resume-session')));
    await tester.pumpAndSettle();
    expect(find.text('Card 3 of 5'), findsOneWidget);

    // Note on the current card.
    await tester.tap(find.byKey(const ValueKey('note')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-field')),
      'Remember the guard clause',
    );
    await tester.tap(find.byKey(const ValueKey('save-note')));
    await tester.pumpAndSettle();
    expect(
      (await db.select(db.notes).getSingle()).body,
      'Remember the guard clause',
    );

    for (var i = 3; i <= 5; i++) {
      await tester.tap(find.byKey(const ValueKey('reveal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('grade-easy')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Session complete'), findsOneWidget);
    expect(find.text('4 cards rated'), findsOneWidget);
    expect(find.text('1 skipped'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finish')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tab-progress')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('1 day in a row'), findsOneWidget);
    expect(find.text('Rated today'), findsOneWidget);

    await tearDownApp(tester, db);
  });

  testWidgets('settings change theme and language at once', (tester) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);

    await tester.tap(find.byKey(const ValueKey('locale-pl')));
    await tester.pumpAndSettle();
    expect(find.text('Ustawienia'), findsOneWidget);
    expect(find.text('Motyw'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Nauka'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
