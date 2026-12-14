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

  testWidgets('a highlight spans the whole width of the listing', (
    tester,
  ) async {
    Size highlightOf(String text) => tester.getSize(
      find
          .ancestor(of: find.text(text), matching: find.byType(Container))
          .first,
    );
    for (final wrap in [false, true]) {
      await tester.pumpWidget(
        _host(
          CodeView(
            wrap: wrap,
            lines: [
              const CodeLine(1, 'short', highlight: true),
              CodeLine(2, long),
              const CodeLine(3, 'x', highlight: true),
            ],
          ),
        ),
      );
      final width = highlightOf(long).width;
      expect(highlightOf('short').width, width);
      expect(highlightOf('x').width, width);
      // The listing has 16 px of padding inside its 300 px.
      expect(width, greaterThanOrEqualTo(300 - 16));
    }

    // Short lines still reach the right edge.
    await tester.pumpWidget(
      _host(
        const CodeView(
          lines: [CodeLine(1, 'a', highlight: true), CodeLine(2, 'bb')],
        ),
      ),
    );
    expect(highlightOf('a').width, 300 - 16);
  });
}
