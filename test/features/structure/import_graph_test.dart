import 'package:explain_my_code/features/source/ui/source_viewer_screen.dart';
import 'package:explain_my_code/features/structure/ui/import_graph_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/fonts.dart';
import '../../helpers/test_app.dart';

void _useWindow(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  addTearDown(tester.view.reset);
}

/// Opens the dependencies of a file of the built-in example through its
/// source.
Future<void> _openGraph(WidgetTester tester, String path) async {
  await tester.tap(find.byKey(const ValueKey('try-example')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('folder-map')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('dir-lib')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('map-file-$path')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('show-imports')));
  await tester.pumpAndSettle();
}

RenderParagraph _label(WidgetTester tester, String key) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(RichText),
      ),
    );

void main() {
  // Node widths depend on the font.
  setUpAll(loadRoboto);

  testWidgets('a narrow phone shows whole names and nodes open files', (
    tester,
  ) async {
    _useWindow(tester, const Size(344, 882));
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await _openGraph(tester, 'lib/shopping_list.dart');

    expect(_label(tester, 'graph-center').didExceedMaxLines, isFalse);
    expect(_label(tester, 'graph-in-lib/main.dart').didExceedMaxLines, isFalse);
    expect(find.text('Imports (0)'), findsOneWidget);
    expect(find.text('No imports found.'), findsOneWidget);
    expect(find.text('Imported by (1)'), findsOneWidget);
    expect(find.text('No stored file imports this file.'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('graph-in-lib/main.dart')));
    await tester.pumpAndSettle();
    expect(find.text('lib/main.dart'), findsOneWidget);
    expect(_label(tester, 'graph-center').text.toPlainText(), 'main.dart');
    expect(
      _label(tester, 'graph-out-lib/shopping_list.dart').didExceedMaxLines,
      isFalse,
    );
    expect(find.text('Imports (1)'), findsOneWidget);
    expect(find.text('Imported by (0)'), findsOneWidget);
    expect(find.text('No stored file imports this file.'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('graph-out-lib/shopping_list.dart')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Imported by (1)'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('going between a graph and its source does not stack screens', (
    tester,
  ) async {
    _useWindow(tester, const Size(393, 852));
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await _openGraph(tester, 'lib/main.dart');

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('open-source')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('show-imports')));
      await tester.pumpAndSettle();
      expect(
        find.byType(ImportGraphScreen, skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byType(SourceViewerScreen, skipOffstage: false),
        findsOneWidget,
      );
    }
    // Following the edges back and forth keeps one graph per file.
    for (final key in [
      'graph-out-lib/shopping_list.dart',
      'graph-in-lib/main.dart',
      'graph-out-lib/shopping_list.dart',
    ]) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    expect(
      find.byType(ImportGraphScreen, skipOffstage: false),
      findsNWidgets(2),
    );

    // Back leads to the screens that opened the first graph.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('lib/main.dart'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ImportGraphScreen), findsNothing);
    expect(find.byType(SourceViewerScreen), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('arrows meet the nodes on a wide screen', (tester) async {
    _useWindow(tester, const Size(1280, 800));
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await _openGraph(tester, 'lib/main.dart');

    final center = tester.getRect(find.byKey(const ValueKey('graph-center')));
    final imported = tester.getRect(
      find.byKey(const ValueKey('graph-out-lib/shopping_list.dart')),
    );
    expect(imported.left - center.right, inInclusiveRange(20, 48));
    expect(center.center.dy, moreOrLessEquals(imported.center.dy));
    // The two nodes sit in the middle, not in thirds of the width.
    expect((center.left + imported.right) / 2, moreOrLessEquals(640));
    await tearDownApp(tester, db);
  });
}
