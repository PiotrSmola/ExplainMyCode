import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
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

  Future<AppDatabase> openBrowser(WidgetTester tester) async {
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: FixedClock(DateTime(2026, 6, 1, 18)),
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('browse-cards')));
    await tester.pumpAndSettle();
    return db;
  }

  testWidgets('locate cards do not give their answer away', (tester) async {
    final db = await openBrowser(tester);
    final locate = (await db.select(db.cards).get())
        .where((c) => c.kind == 'locate')
        .toList();
    expect(locate, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('kind-locate')));
    await tester.pumpAndSettle();
    for (final card in locate) {
      final payload = CardPayload.fromJson(card.payload);
      final tile = find.byKey(ValueKey('card-tile-${card.cardId}'));
      await tester.scrollUntilVisible(
        tile,
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: tile, matching: find.byType(Text)),
          )
          .map((w) => w.data)
          .join(' ');
      expect(texts, contains('line ${payload.probeLine}'));
      expect(texts, isNot(contains(payload.label)));
      expect(texts, isNot(contains('lines ${card.startLine}–${card.endLine}')));
    }

    // The answer is not found by searching for it.
    tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        )
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    final card = locate.first;
    final label = CardPayload.fromJson(card.payload).label;
    await tester.enterText(find.byKey(const ValueKey('card-search')), label);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('card-tile-${card.cardId}')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('clear-filters')));
    await tester.pumpAndSettle();

    // Nor in the preview before the reveal.
    await tester.tap(find.byKey(const ValueKey('kind-locate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('card-tile-${card.cardId}')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('lines ${card.startLine}–${card.endLine}'),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('lines ${card.startLine}–${card.endLine}'),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });

  testWidgets('filter chips count what the search finds', (tester) async {
    final db = await openBrowser(tester);
    final total = (await db.select(db.cards).get()).length;
    expect(find.text('All $total'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('card-search')),
      'weekly_report',
    );
    await tester.pumpAndSettle();
    final shown = (await db.select(db.cards).get())
        .where((c) => c.path.contains('weekly_report'))
        .length;
    expect(find.text('All $shown'), findsOneWidget);
    expect(find.text('New $shown'), findsOneWidget);
    expect(find.text('$shown cards shown'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clear-search')));
    await tester.pumpAndSettle();

    // A reported card still counts under "All".
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flag-card')));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('All $total'), findsOneWidget);
    expect(find.text('Reported 1'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('chosen chips keep their size and show a check mark', (
    tester,
  ) async {
    final db = await openBrowser(tester);
    for (final key in ['filter-due', 'kind-explain']) {
      final before = tester.getSize(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(ValueKey(key))), before);
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('kind-explain')),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });

  testWidgets('a short window scrolls the chips sideways and shows cards', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(852, 393);
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: FixedClock(DateTime(2026, 6, 1, 18)),
    );
    for (final key in ['try-example', 'browse-cards']) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    final rows = find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
    );
    expect(rows, findsNWidgets(2));
    expect(
      find.descendant(
        of: rows.first,
        matching: find.byKey(const ValueKey('filter-due')),
      ),
      findsOneWidget,
    );
    final tiles = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('card-tile-'),
    );
    expect(tester.getRect(tiles.first).bottom, lessThanOrEqualTo(393));
    expect(tester.takeException(), isNull);
    await tearDownApp(tester, db);
  });

  testWidgets('the next button has its arrow after the label', (tester) async {
    final db = await openBrowser(tester);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('next-card'));
    final arrow = tester.getCenter(
      find.descendant(of: next, matching: find.byIcon(Icons.chevron_right)),
    );
    final label = tester.getCenter(
      find.descendant(of: next, matching: find.text('Next')),
    );
    expect(arrow.dx, greaterThan(label.dx));
    await tearDownApp(tester, db);
  });
}
