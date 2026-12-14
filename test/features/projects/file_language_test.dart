import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'file_picker_test.dart' show openPicker;

void main() {
  testWidgets('changing the language of a file says it is done', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main(a, b):\n    total = a + b\n    return total\n',
      },
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(ListTile, 'src/app.py');
    await tester.scrollUntilVisible(tile, 100);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: tile, matching: find.byType(PopupMenuButton<String>)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change language'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(SimpleDialogOption, 'Text'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(SimpleDialog),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.widgetWithText(SimpleDialogOption, 'Text'));
    await tester.pumpAndSettle();
    expect(find.text('Language of src/app.py: Text.'), findsOneWidget);
    expect(find.textContaining('Text •'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
