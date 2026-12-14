import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/now.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// Counts that depend on the time move on while the app stays open, without
/// any change in the data.
void main() {
  late AppDatabase db;
  late FixedClock clock;

  Future<void> open(WidgetTester tester) async {
    db = memoryDatabase();
    clock = FixedClock(DateTime.utc(2026, 6, 1, 12));
    await tester.runAsync(() async {
      final library = LibraryRepository(db, clock: clock);
      await installSampleProject(library, CardRepository(db, library));
      final ids = [for (final c in await db.select(db.cards).get()) c.cardId];
      // Two cards are due in two hours, and one was rated just now.
      await (db.update(
        db.cards,
      )..where((c) => c.cardId.isIn(ids.take(2)))).write(
        CardsCompanion(
          status: const Value('active'),
          reps: const Value(1),
          dueUtc: Value(clock.now().add(const Duration(hours: 2))),
        ),
      );
      await db
          .into(db.reviews)
          .insert(
            ReviewsCompanion.insert(
              cardId: ids.first,
              grade: 'good',
              atUtc: clock.now(),
              dueUtc: clock.now().add(const Duration(hours: 2)),
              step: 1,
            ),
          );
    });
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: clock,
    );
  }

  Future<void> later(WidgetTester tester, Duration time) async {
    clock.advance(time);
    await tester.pump(NowNotifier.interval);
    await tester.pumpAndSettle();
  }

  testWidgets('the study tab counts the cards due now', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No reviews due'), findsOneWidget);
    await later(tester, const Duration(hours: 2));
    expect(find.textContaining('2 reviews due'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('the card browser counts the cards due now', (tester) async {
    await open(tester);
    await tester.tap(find.text('explainmycode/example'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('browse-cards')));
    await tester.pumpAndSettle();
    expect(find.text('Due 0'), findsOneWidget);
    await later(tester, const Duration(hours: 2));
    expect(find.text('Due 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-due')));
    await tester.pumpAndSettle();
    expect(find.text('2 cards shown'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('progress starts a new day at midnight', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('tab-progress')));
    await tester.pumpAndSettle();
    Finder ratedToday(String count) => find.descendant(
      of: find.ancestor(
        of: find.text('Rated today'),
        matching: find.byType(Card),
      ),
      matching: find.text(count),
    );
    expect(ratedToday('1'), findsOneWidget);
    expect(find.text('1 day in a row'), findsOneWidget);
    await later(tester, const Duration(days: 1));
    expect(ratedToday('0'), findsOneWidget);
    expect(find.text('1 day in a row'), findsOneWidget);
    await later(tester, const Duration(days: 1));
    expect(find.text('No streak yet'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
