import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// Opens a file of the built-in example in the source viewer.
Future<void> openExampleFile(WidgetTester tester, String path) async {
  await tester.tap(find.byKey(const ValueKey('try-example')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('folder-map')));
  await tester.pumpAndSettle();
  final dir = path.substring(0, path.lastIndexOf('/'));
  await tester.tap(find.byKey(ValueKey('dir-$dir')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('map-file-$path')));
  await tester.pumpAndSettle();
}

Future<void> selectLines(WidgetTester tester, int first, int last) async {
  await tester.tap(find.byKey(ValueKey('line-$first')));
  await tester.pump();
  await tester.tap(find.byKey(ValueKey('line-$last')));
  await tester.pump();
}

Future<int> cardCount(AppDatabase db) async =>
    (await db.select(db.cards).get()).length;

void main() {
  final offline = FakeRepoSource(
    error: const RepoSourceException(RepoErrorKind.network),
  );

  testWidgets('own cards on lines that already have cards add nothing', (
    tester,
  ) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: offline, db: db);
    await openExampleFile(tester, 'lib/shopping_list.dart');
    final before = await cardCount(db);
    final payloads = {
      for (final c in await db.select(db.cards).get()) c.cardId: c.payload,
    };

    // Lines 7–13 hold the add method, which has automatic cards.
    await selectLines(tester, 7, 13);
    await tester.tap(find.byKey(const ValueKey('create-cards')));
    await tester.pumpAndSettle();
    expect(find.text('These lines already have cards.'), findsOneWidget);
    expect(await cardCount(db), before);
    expect({
      for (final c in await db.select(db.cards).get()) c.cardId: c.payload,
    }, payloads);

    // Lines without cards still get one.
    await selectLines(tester, 2, 5);
    await tester.tap(find.byKey(const ValueKey('create-cards')));
    await tester.pumpAndSettle();
    expect(find.text('1 card created.'), findsOneWidget);
    expect(await cardCount(db), before + 1);
    await tearDownApp(tester, db);
  });
}
