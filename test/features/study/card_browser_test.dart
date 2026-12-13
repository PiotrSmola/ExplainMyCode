import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('search, filters and restoring a reported card', (tester) async {
    final db = memoryDatabase();
    final offline = FakeRepoSource(
      error: const RepoSourceException(RepoErrorKind.network),
    );
    await pumpTestApp(
      tester,
      source: offline,
      db: db,
      clock: FixedClock(DateTime(2026, 6, 1, 18)),
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('browse-cards')));
    await tester.pumpAndSettle();

    expect(find.text('docs/GUIDE.md'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('card-search')),
      'weekly_report',
    );
    await tester.pumpAndSettle();
    expect(find.text('tools/weekly_report.py'), findsOneWidget);
    expect(find.text('docs/GUIDE.md'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('card-search')), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('No cards shown'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clear-filters')));
    await tester.pumpAndSettle();
    expect(find.text('docs/GUIDE.md'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-flagged')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No reported cards'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-all')));
    await tester.pumpAndSettle();

    // Report the first card from the preview.
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flag-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('restore-card')), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-flagged')));
    await tester.pumpAndSettle();
    expect(find.text('1 card shown'), findsOneWidget);
    final restore = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('restore-'),
    );
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(find.text('The card is back in sessions.'), findsOneWidget);
    expect(find.text('No cards shown'), findsOneWidget);
    final statuses = (await db.select(db.cards).get()).map((c) => c.status);
    expect(statuses, isNot(contains('flagged')));

    await tearDownApp(tester, db);
  });
}
