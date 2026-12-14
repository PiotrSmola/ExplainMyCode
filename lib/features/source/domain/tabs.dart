/// Columns between tab stops when code is shown.
const tabWidth = 4;

/// [line] with each tab replaced by spaces up to the next tab stop, so code
/// indented with tabs keeps its shape on screen. Text fields draw a tab as
/// a narrow gap of their own choosing otherwise. Each character counts as
/// one column.
String expandTabs(String line, {int width = tabWidth}) {
  if (!line.contains('\t')) return line;
  final out = StringBuffer();
  var column = 0;
  for (final rune in line.runes) {
    if (rune == 0x09) {
      final spaces = width - column % width;
      out.write(' ' * spaces);
      column += spaces;
    } else {
      out.writeCharCode(rune);
      column++;
    }
  }
  return out.toString();
}

/// The number of columns [line] takes once tabs are expanded.
int expandedLength(String line, {int width = tabWidth}) {
  if (!line.contains('\t')) return line.length;
  var column = 0;
  for (final rune in line.runes) {
    column += rune == 0x09 ? width - column % width : 1;
  }
  return column;
}
