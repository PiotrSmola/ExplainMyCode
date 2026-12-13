import 'package:explain_my_code/features/source/ui/code_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(
    body: SizedBox(width: 300, child: SingleChildScrollView(child: child)),
  ),
);

void main() {
  final long = 'final value = ${List.filled(40, 'part').join(' + ')};';

  testWidgets('long lines scroll sideways or wrap without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(CodeView(lines: [CodeLine(1, long), const CodeLine(2, 'end')])),
    );
    final scrolling = tester.getSize(find.byType(CodeView)).height;
    expect(find.byType(SingleChildScrollView), findsNWidgets(2));

    await tester.pumpWidget(
      _host(
        CodeView(
          wrap: true,
          lines: [CodeLine(1, long), const CodeLine(2, 'end')],
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(CodeView)).height,
      greaterThan(scrolling),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('screen readers get the code once, without line numbers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        const CodeView(
          lines: [
            CodeLine(41, 'return total;'),
            CodeLine(42, '█████', semanticLabel: 'Hidden line'),
          ],
        ),
      ),
    );
    expect(find.bySemanticsLabel('return total;'), findsOneWidget);
    expect(find.bySemanticsLabel('Hidden line'), findsOneWidget);
    expect(find.bySemanticsLabel('41'), findsNothing);
    expect(find.bySemanticsLabel('█████'), findsNothing);
    expect(find.byType(SelectionArea), findsOneWidget);
    handle.dispose();
  });
}
