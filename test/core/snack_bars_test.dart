import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:explain_my_code/core/layout/list_detail_layout.dart';
import 'package:explain_my_code/core/layout/snack_bars.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _useWindow(WidgetTester tester, Size size, {bool halfOpen = false}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.view.displayFeatures = [
    if (halfOpen)
      DisplayFeature(
        bounds: Rect.fromLTWH(size.width / 2, 0, 0, size.height),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
  ];
  addTearDown(tester.view.reset);
}

/// A screen whose button shows a snack bar saying '[name] message'.
Widget _screen(String name) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: FilledButton(
        onPressed: () =>
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('$name message'))),
        child: Text(name),
      ),
    ),
  ),
);

Widget _app(Widget home) => MaterialApp(
  builder: (context, child) => ReadableSnackBars(child: child!),
  home: home,
);

Widget _panes() =>
    ListDetailLayout(list: _screen('list'), detail: _screen('detail'));

/// Where the snack bar of the screen called [name] is drawn.
Future<Rect> _show(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  return tester.getRect(
    find
        .ancestor(
          of: find.text('$name message'),
          matching: find.byType(Material),
        )
        .first,
  );
}

void main() {
  testWidgets('compact windows keep snack bars across the screen', (
    tester,
  ) async {
    _useWindow(tester, const Size(393, 852));
    await tester.pumpWidget(_app(_screen('window')));

    final bar = await _show(tester, 'window');
    expect(bar.left, 0);
    expect(bar.width, 393);
  });

  testWidgets('wide windows centre a snack bar of limited width', (
    tester,
  ) async {
    _useWindow(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(_screen('window')));

    final bar = await _show(tester, 'window');
    expect(bar.width, ReadableSnackBars.maxWidth);
    expect(bar.center.dx, 640);
  });

  testWidgets('snack bars stay inside the pane that shows them', (
    tester,
  ) async {
    _useWindow(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(_panes()));

    // The list takes 440 of the 1280 points, a divider one more.
    final list = await _show(tester, 'list');
    expect(list.left, 16);
    expect(list.right, 440 - 16);
    final detail = await _show(tester, 'detail');
    expect(detail.width, ReadableSnackBars.maxWidth);
    expect(detail.center.dx, (441 + 1280) / 2);
  });

  testWidgets('another item beside the list starts without old messages', (
    tester,
  ) async {
    _useWindow(tester, const Size(1280, 800));
    Widget panes(String item) => ListDetailLayout(
      list: _screen('list'),
      detail: KeyedSubtree(key: ValueKey(item), child: _screen(item)),
    );
    await tester.pumpWidget(_app(panes('first')));
    await _show(tester, 'first');

    // The same item keeps its message, the next one does not show it.
    await tester.pumpWidget(_app(panes('first')));
    await tester.pumpAndSettle();
    expect(find.text('first message'), findsOneWidget);
    await tester.pumpWidget(_app(panes('second')));
    await tester.pumpAndSettle();
    expect(find.text('first message'), findsNothing);
    await _show(tester, 'second');
    expect(find.text('second message'), findsOneWidget);
  });

  testWidgets('snack bars keep clear of a fold in the middle', (tester) async {
    _useWindow(tester, const Size(690, 830), halfOpen: true);
    await tester.pumpWidget(_app(_screen('window')));

    final window = await _show(tester, 'window');
    expect(window.left, 16);
    expect(window.right, 345 - 16);

    // A new app, so that the first message does not hold back the next.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(_panes()));
    final list = await _show(tester, 'list');
    expect(list.left, 16);
    expect(list.right, 345 - 16);
    final detail = await _show(tester, 'detail');
    expect(detail.left, 346 + 16);
    expect(detail.right, 690 - 16);
  });

  testWidgets('resizing the window with buttons on screen works', (
    tester,
  ) async {
    _useWindow(tester, const Size(393, 852));
    await tester.pumpWidget(_app(_screen('window')));
    _useWindow(tester, const Size(1280, 800));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    _useWindow(tester, const Size(393, 852));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final bar = await _show(tester, 'window');
    expect(bar.width, 393);
  });
}
