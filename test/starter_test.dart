import 'package:explain_my_code/domain/recall.dart';
import 'package:explain_my_code/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Masking works with any language and protects the source', () {
    expect(maskLine(example, 3), isNot(contains('due < today')));
    expect(example, contains('due < today'));
    expect(maskLine('x\ny\nz', 1), 'x\n    …\nz');
  });
  testWidgets('Hide and reveal the example', (tester) async {
    await tester.pumpWidget(const Starter());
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
  });
}
