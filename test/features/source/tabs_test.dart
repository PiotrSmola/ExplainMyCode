import 'package:explain_my_code/features/source/domain/tabs.dart';
import 'package:explain_my_code/features/source/ui/code_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a tab moves to the next stop of four columns', () {
    expect(expandTabs('\treturn;'), '    return;');
    expect(expandTabs('\t\treturn;'), '        return;');
    expect(expandTabs('ab\tc'), 'ab  c');
    expect(expandTabs('abcd\te'), 'abcd    e');
    expect(expandTabs('  \tx'), '    x');
    expect(expandTabs('no tabs'), 'no tabs');
    expect(expandedLength('ab\tc'), 5);
    expect(expandedLength('plain'), 5);
  });

  testWidgets('code indented with tabs keeps its shape', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CodeView(
            lines: [
              CodeLine(1, 'void main() {'),
              CodeLine(2, '\tif (ok) {'),
              CodeLine(3, '\t\treturn;'),
              CodeLine(4, '\t}'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('    if (ok) {'), findsOneWidget);
    expect(find.text('        return;'), findsOneWidget);
    expect(find.textContaining('\t'), findsNothing);
  });
}
