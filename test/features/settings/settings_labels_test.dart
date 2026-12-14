import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/fonts.dart';
import '../../helpers/test_app.dart';

const _numbers = [
  '85%',
  '100%',
  '115%',
  '130%',
  '3',
  '5',
  '10',
  '20',
  '50',
  '100',
  '200',
];

/// Every label is on one line, inside its button, and shrinks no more than
/// [minScale].
void _expectWhole(
  WidgetTester tester,
  List<String> labels, {
  required double minScale,
}) {
  final segments = find.byWidgetPredicate((w) => w is SegmentedButton);
  for (final label in labels) {
    final text = find.descendant(of: segments, matching: find.text(label));
    expect(text, findsOneWidget, reason: label);
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final lines = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        )
        .map((box) => box.top.round())
        .toSet();
    expect(lines, hasLength(1), reason: '"$label" breaks into lines');

    final shown = tester.getRect(text);
    expect(
      shown.width / paragraph.size.width,
      greaterThanOrEqualTo(minScale - 0.01),
      reason: '"$label" shrinks too much',
    );
    final button = tester.getRect(
      find.ancestor(of: text, matching: segments).first,
    );
    expect(
      shown.left >= button.left && shown.right <= button.right,
      isTrue,
      reason: '"$label" is clipped',
    );
  }
}

void main() {
  // Widths depend on the font.
  setUpAll(loadRoboto);

  for (final scale in [1.0, 1.3]) {
    testWidgets('setting labels stay whole at 344 dp with text at $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(344 * 3, 882 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = memoryDatabase();
      await pumpTestApp(tester, source: FakeRepoSource(), db: db);
      await tester.tap(find.byKey(const ValueKey('open-settings')).first);
      await tester.pumpAndSettle();
      // Larger text never makes a label smaller than at the normal size.
      final minScale = 1 / scale;

      _expectWhole(tester, [
        'System',
        'Light',
        'Dark',
        ..._numbers,
      ], minScale: minScale);

      await tester.tap(find.byKey(const ValueKey('locale-pl')));
      await tester.pumpAndSettle();
      _expectWhole(tester, [
        'Systemowy',
        'Jasny',
        'Ciemny',
        ..._numbers,
      ], minScale: minScale);
      await tearDownApp(tester, db);
    });
  }
}
