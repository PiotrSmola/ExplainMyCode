import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/fonts.dart';
import '../../helpers/test_app.dart';

/// Lines of the interview button's label, by the text they hold.
List<String> _interviewLines(WidgetTester tester) {
  // The label, not the icon, which is drawn as text too.
  final label = find.descendant(
    of: find.descendant(
      of: find.byKey(const ValueKey('start-interview')),
      matching: find.byType(Text),
    ),
    matching: find.byType(RichText),
  );
  final paragraph = tester.renderObject<RenderParagraph>(label);
  final text = paragraph.text.toPlainText();
  final lines = <double, StringBuffer>{};
  for (var i = 0; i < text.length; i++) {
    final box = paragraph
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .first;
    lines.putIfAbsent(box.top, StringBuffer.new).write(text[i]);
  }
  return [for (final line in lines.values) line.toString().trim()];
}

void main() {
  // Line breaks depend on the font.
  setUpAll(loadRoboto);

  testWidgets('on a narrow screen the interview hint moves down whole', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();

    expect(_interviewLines(tester), [
      'Practice interview',
      '(answer out loud)',
    ]);

    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('locale-pl')));
    await tester.pumpAndSettle();
    // The Polish tooltip is not "Back", which pageBack looks for.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_interviewLines(tester), ['Rozmowa próbna', '(odpowiadaj na głos)']);
    await tearDownApp(tester, db);
  });
}
