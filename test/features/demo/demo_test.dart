import 'package:explain_my_code/features/demo/recall.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  test('Masking works with any language and protects the source', () {
    expect(maskLine(example, 3), isNot(contains('due < today')));
    expect(example, contains('due < today'));
    expect(maskLine('x\ny\nz', 1), 'x\n    …\nz');
  });

  testWidgets('Hide and reveal the built-in example', (tester) async {
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    final btn = find.byKey(const ValueKey('toggle'));
    final answer = find.textContaining('due < today');
    expect(answer, findsNothing);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(answer, findsOneWidget);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(answer, findsNothing);
    await tearDownApp(tester, db);
  });
}
