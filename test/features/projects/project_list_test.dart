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

void main() {
  testWidgets('due counts follow the time while the app stays open', (
    tester,
  ) async {
    final db = memoryDatabase();
    final clock = FixedClock(DateTime.utc(2026, 6, 1, 18));
    await tester.runAsync(() async {
      final library = LibraryRepository(db, clock: clock);
      await installSampleProject(library, CardRepository(db, library));
      final ids = [for (final c in await db.select(db.cards).get()) c.cardId];
      // Two cards are due in two hours, three more in five hours.
      for (final (cards, hours) in [
        (ids.take(2), 2),
        (ids.skip(2).take(3), 5),
      ]) {
        await (db.update(db.cards)..where((c) => c.cardId.isIn(cards))).write(
          CardsCompanion(
            status: const Value('active'),
            reps: const Value(1),
            dueUtc: Value(clock.now().add(Duration(hours: hours))),
          ),
        );
      }
    });
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: clock,
    );
    expect(find.textContaining('due'), findsNothing);

    // Without any change in the data, the list follows the clock.
    clock.advance(const Duration(hours: 2));
    await tester.pump(NowNotifier.interval);
    await tester.pumpAndSettle();
    expect(find.textContaining('2 due'), findsOneWidget);

    // Back from the background, the count is right away up to date.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    clock.advance(const Duration(hours: 3));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('5 due'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
