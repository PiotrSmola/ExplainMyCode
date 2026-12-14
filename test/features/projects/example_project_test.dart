import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('the example description follows the language of the app', (
    tester,
  ) async {
    const english =
        'Short synthetic files bundled with the app for offline practice.';
    const polish =
        'Krótkie syntetyczne pliki dołączone do aplikacji, do ćwiczeń offline.';
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    expect(find.text(english), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('locale-pl')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('project-$sampleRepoId')));
    await tester.pumpAndSettle();
    expect(find.text(polish), findsOneWidget);
    expect(find.text(english), findsNothing);
    expect(
      find.text(
        'Wbudowany przykład napisany dla tej aplikacji. Działa offline.',
      ),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });
}
