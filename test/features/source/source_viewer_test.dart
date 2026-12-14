import 'package:explain_my_code/app/theme.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/source/ui/source_viewer_screen.dart';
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

/// The code text of line [number].
Text lineText(WidgetTester tester, int number) => tester.widget<Text>(
  find
      .descendant(
        of: find.byKey(ValueKey('line-$number')),
        matching: find.byType(Text),
      )
      .last,
);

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

  testWidgets('the source viewer follows the code size and wrap settings', (
    tester,
  ) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: offline, db: db);
    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('130%'));
    await tester.tap(find.byKey(const ValueKey('wrap-code')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openExampleFile(tester, 'lib/shopping_list.dart');
    final context = tester.element(find.byType(SourceViewerScreen));
    expect(
      lineText(tester, 1).style!.fontSize,
      codeStyle(context, scale: 1.3).fontSize,
    );
    expect(lineText(tester, 1).softWrap, isTrue);
    expect(
      find.descendant(
        of: find.byType(SourceViewerScreen),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
      reason: 'wrapped lines need no sideways scrolling',
    );

    // The button still turns wrapping off for this screen.
    await tester.tap(find.byKey(const ValueKey('wrap-lines')));
    await tester.pumpAndSettle();
    expect(lineText(tester, 1).softWrap, isFalse);
    await tearDownApp(tester, db);
  });
}
