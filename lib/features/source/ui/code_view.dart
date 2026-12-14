import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../domain/tabs.dart';

/// One line of code with its original number.
class CodeLine {
  const CodeLine(
    this.number,
    this.text, {
    this.highlight = false,
    this.semanticLabel,
  });

  final int number;
  final String text;
  final bool highlight;

  /// Replaces the text for screen readers, used for hidden parts.
  final String? semanticLabel;
}

/// Read-only code listing with line numbers. Long lines either wrap or
/// scroll horizontally. Content is plain text: nothing is interpreted.
class CodeView extends StatelessWidget {
  const CodeView({
    super.key,
    required this.lines,
    this.wrap = false,
    this.scale = 1,
    this.selectable = true,
  });

  final List<CodeLine> lines;
  final bool wrap;
  final double scale;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final style = codeStyle(context, scale: scale);
    final scheme = Theme.of(context).colorScheme;
    final numberStyle = style.copyWith(color: scheme.onSurfaceVariant);
    final digits = lines.isEmpty ? 1 : '${lines.last.number}'.length;

    Widget row(CodeLine line) {
      // Copying selected code gives the text as shown, with tabs expanded.
      final shown = expandTabs(line.text);
      final Widget text = line.semanticLabel != null
          ? Semantics(
              label: line.semanticLabel,
              excludeSemantics: true,
              child: Text(shown, style: style, softWrap: wrap),
            )
          : Text(shown.isEmpty ? ' ' : shown, style: style, softWrap: wrap);
      return Container(
        color: line.highlight ? scheme.tertiaryContainer : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: wrap ? MainAxisSize.max : MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SelectionContainer.disabled(
                child: SizedBox(
                  width: (digits + 1) * (style.fontSize ?? 14) * 0.62 + 8,
                  child: Text(
                    '${line.number}',
                    style: numberStyle,
                    textAlign: TextAlign.right,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (wrap) Expanded(child: text) else text,
          ],
        ),
      );
    }

    // Every row is as wide as the widest one, so highlights span the whole
    // listing instead of ending with the text of their line.
    Widget column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final line in lines) row(line)],
    );
    // One selection area for the whole listing: several lines can be
    // selected at once and screen readers see plain text, not one text
    // field per line. Line numbers are left out of the selection.
    if (selectable) column = SelectionArea(child: column);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      width: double.infinity,
      child: wrap ? column : FullWidthLines(child: column),
    );
  }
}

/// Scrolls [child] sideways when its lines are longer than the space, and
/// makes it at least as wide as the space and as wide as its longest line,
/// so that line backgrounds reach the edge.
class FullWidthLines extends StatelessWidget {
  const FullWidthLines({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: constraints.maxWidth),
        child: IntrinsicWidth(child: child),
      ),
    ),
  );
}
