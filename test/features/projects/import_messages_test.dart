import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'file_picker_test.dart' show openPicker;

void main() {
  testWidgets('a file that was not saved is named with the reason', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 20,
        'src/data.py': 'x = 1\n\u0000\u0001\u0002\n' * 20,
      },
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    expect(find.text('Selected 2 of 3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    expect(find.text('Files to study'), findsOneWidget);
    expect(
      find.text('Not saved: src/data.py (binary content)'),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });
}
