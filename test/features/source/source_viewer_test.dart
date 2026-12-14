import 'package:explain_my_code/app/theme.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/source/ui/source_viewer_screen.dart';
import 'package:explain_my_code/features/study/ui/card_view.dart';
import 'package:explain_my_code/l10n/strings.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Background of line [number]; set while the line is selected or marked.
Color? lineColor(WidgetTester tester, int number) => tester
    .widget<Container>(
      find
          .descendant(
            of: find.byKey(ValueKey('line-$number')),
            matching: find.byType(Container),
          )
          .first,
    )
    .color;

/// Shows a long file on its own, with code wrapping set to [wrap].
Future<void> pumpLongFile(
  WidgetTester tester, {
  required bool wrap,
  int? line,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        codeWrapProvider.overrideWithValue(wrap),
        codeScaleProvider.overrideWithValue(1),
      ],
      child: MaterialApp(
        localizationsDelegates: Strings.localizationsDelegates,
        supportedLocales: Strings.supportedLocales,
        home: SourceViewerScreen(
          title: 'long.txt',
          lines: [
            for (var i = 1; i <= 400; i++)
              i.isEven ? 'line $i is long enough to wrap ' * 8 : 'line $i',
          ],
          initialLine: line,
          highlight: line == null ? null : (line, line),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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

  testWidgets('one line is not a range yet, and Back clears a selection', (
    tester,
  ) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: offline, db: db);
    await openExampleFile(tester, 'lib/shopping_list.dart');
    FilledButton create() =>
        tester.widget(find.byKey(const ValueKey('create-cards')));

    await tester.tap(find.byKey(const ValueKey('line-2')));
    await tester.pump();
    expect(find.text('line 2'), findsOneWidget);
    expect(find.text('lines 2–2'), findsNothing);
    expect(find.text('Select between 2 and 30 lines.'), findsOneWidget);
    expect(create().onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('line-5')));
    await tester.pump();
    expect(find.text('lines 2–5'), findsOneWidget);
    expect(find.text('Select between 2 and 30 lines.'), findsNothing);
    expect(create().onPressed, isNotNull);

    // System Back first clears the selection, then leaves the file.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourceViewerScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('create-cards')), findsNothing);
    expect(lineColor(tester, 2), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourceViewerScreen), findsNothing);
    await tearDownApp(tester, db);
  });

  testWidgets('touch, hold and drag selects lines without exact taps', (
    tester,
  ) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: offline, db: db);
    await openExampleFile(tester, 'lib/shopping_list.dart');
    Offset centre(int line) =>
        tester.getCenter(find.byKey(ValueKey('line-$line')));

    final gesture = await tester.startGesture(centre(3));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(find.text('line 3'), findsOneWidget);
    await gesture.moveTo(centre(6));
    await tester.pump();
    await gesture.moveTo(centre(9));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.text('lines 3–9'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('create-cards')));
    await tester.pumpAndSettle();
    expect(find.textContaining('created'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('the wrap button shows that it is on', (tester) async {
    await pumpLongFile(tester, wrap: false);
    Color? background() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byKey(const ValueKey('wrap-lines')),
                matching: find.byType(Material),
              )
              .first,
        )
        .color;
    final off = background();
    await tester.tap(find.byKey(const ValueKey('wrap-lines')));
    await tester.pumpAndSettle();
    final scheme = Theme.of(tester.element(find.byType(SourceViewerScreen)))
        .colorScheme;
    expect(background(), scheme.secondaryContainer);
    expect(background(), isNot(off));
  });

  for (final wrap in [false, true]) {
    testWidgets('a far line is brought into view (wrap: $wrap)', (
      tester,
    ) async {
      await pumpLongFile(tester, wrap: wrap, line: 301);
      final row = find.byKey(const ValueKey('line-301'));
      expect(row, findsOneWidget);
      final list = tester.getRect(find.byType(ListView));
      expect(list.contains(tester.getRect(row).center), isTrue);
      final scheme = Theme.of(tester.element(row)).colorScheme;
      expect(lineColor(tester, 301), scheme.tertiaryContainer);
    });
  }

  testWidgets('an import opens its file at the line of the import', (
    tester,
  ) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: offline, db: db);
    await openExampleFile(tester, 'lib/main.dart');
    await tester.tap(find.byKey(const ValueKey('show-imports')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show line 1'));
    await tester.pumpAndSettle();
    final scheme = Theme.of(tester.element(find.byType(SourceViewerScreen)))
        .colorScheme;
    expect(lineColor(tester, 1), scheme.tertiaryContainer);
    expect(lineColor(tester, 2), isNull);
    await tearDownApp(tester, db);
  });
}
