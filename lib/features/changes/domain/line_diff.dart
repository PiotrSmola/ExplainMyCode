import 'dart:math' as math;
import 'dart:typed_data';

enum DiffType { same, added, removed }

/// One line of a diff with 1-based numbers on each side.
class DiffLine {
  const DiffLine(this.type, this.text, {this.oldLine, this.newLine});

  final DiffType type;
  final String text;
  final int? oldLine;
  final int? newLine;
}

/// A group of changes with a few lines of context.
class DiffHunk {
  const DiffHunk(this.lines);

  final List<DiffLine> lines;

  Iterable<DiffLine> get removed =>
      lines.where((l) => l.type == DiffType.removed);
  Iterable<DiffLine> get added => lines.where((l) => l.type == DiffType.added);

  /// Lines of the new version covered by the hunk, for linking a card.
  (int, int)? get newRange {
    final numbers = [
      for (final l in lines)
        if (l.newLine != null) l.newLine!,
    ];
    if (numbers.isEmpty) return null;
    return (numbers.first, numbers.last);
  }
}

class LineDiff {
  const LineDiff(this.lines, {this.approximate = false});

  final List<DiffLine> lines;

  /// True when the files were too different to align line by line; the
  /// changed middle part is then shown as removed and added as a whole.
  final bool approximate;

  int get addedCount => lines.where((l) => l.type == DiffType.added).length;
  int get removedCount => lines.where((l) => l.type == DiffType.removed).length;
  bool get hasChanges => addedCount + removedCount > 0;

  List<DiffHunk> hunks({int context = 3}) {
    final changed = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].type != DiffType.same) i,
    ];
    if (changed.isEmpty) return const [];
    final hunks = <DiffHunk>[];
    var start = math.max(0, changed.first - context);
    var end = math.min(lines.length - 1, changed.first + context);
    for (final i in changed.skip(1)) {
      if (i - context <= end + 1) {
        end = math.min(lines.length - 1, i + context);
      } else {
        hunks.add(DiffHunk(lines.sublist(start, end + 1)));
        start = math.max(0, i - context);
        end = math.min(lines.length - 1, i + context);
      }
    }
    hunks.add(DiffHunk(lines.sublist(start, end + 1)));
    return hunks;
  }
}

/// Above this many cells the middle part is not aligned (about 10 MB).
const _maxCells = 2500000;

String _key(String line) => line.trimRight();

/// Lengths of the common prefix and of the common suffix after it.
(int, int) _commonEnds(List<String> before, List<String> after) {
  var prefix = 0;
  while (prefix < before.length &&
      prefix < after.length &&
      _key(before[prefix]) == _key(after[prefix])) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < before.length - prefix &&
      suffix < after.length - prefix &&
      _key(before[before.length - 1 - suffix]) ==
          _key(after[after.length - 1 - suffix])) {
    suffix++;
  }
  return (prefix, suffix);
}

/// Diffs whose [diffCost] is above this run away from the UI isolate.
const backgroundDiffCells = 250000;

/// Table cells that [diffLines] fills to align the changed middle parts of
/// [before] and [after]. Zero when that part is replaced as a whole, which
/// is cheap. Lets callers move only expensive diffs off the UI isolate.
int diffCost(List<String> before, List<String> after) {
  final (prefix, suffix) = _commonEnds(before, after);
  final cells =
      (before.length - prefix - suffix + 1) *
      (after.length - prefix - suffix + 1);
  return cells <= _maxCells ? cells : 0;
}

/// Line diff of two texts. Lines are compared after removing trailing
/// whitespace, so CRLF and trailing spaces do not count as changes.
LineDiff diffLines(List<String> before, List<String> after) {
  final (prefix, suffix) = _commonEnds(before, after);
  final a = before.sublist(prefix, before.length - suffix);
  final b = after.sublist(prefix, after.length - suffix);
  final out = <DiffLine>[
    for (var i = 0; i < prefix; i++)
      DiffLine(DiffType.same, after[i], oldLine: i + 1, newLine: i + 1),
  ];
  var approximate = false;
  final n = a.length;
  final m = b.length;
  if ((n + 1) * (m + 1) <= _maxCells) {
    // Longest common subsequence, filled from the end.
    final w = m + 1;
    final table = Int32List((n + 1) * w);
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        table[i * w + j] = _key(a[i]) == _key(b[j])
            ? table[(i + 1) * w + j + 1] + 1
            : math.max(table[(i + 1) * w + j], table[i * w + j + 1]);
      }
    }
    var i = 0;
    var j = 0;
    while (i < n || j < m) {
      if (i < n && j < m && _key(a[i]) == _key(b[j])) {
        out.add(
          DiffLine(
            DiffType.same,
            b[j],
            oldLine: prefix + i + 1,
            newLine: prefix + j + 1,
          ),
        );
        i++;
        j++;
      } else if (i < n &&
          (j == m || table[(i + 1) * w + j] >= table[i * w + j + 1])) {
        out.add(DiffLine(DiffType.removed, a[i], oldLine: prefix + i + 1));
        i++;
      } else {
        out.add(DiffLine(DiffType.added, b[j], newLine: prefix + j + 1));
        j++;
      }
    }
  } else {
    approximate = true;
    for (var i = 0; i < n; i++) {
      out.add(DiffLine(DiffType.removed, a[i], oldLine: prefix + i + 1));
    }
    for (var j = 0; j < m; j++) {
      out.add(DiffLine(DiffType.added, b[j], newLine: prefix + j + 1));
    }
  }
  for (var k = 0; k < suffix; k++) {
    final oi = before.length - suffix + k;
    final ni = after.length - suffix + k;
    out.add(
      DiffLine(DiffType.same, after[ni], oldLine: oi + 1, newLine: ni + 1),
    );
  }
  return LineDiff(out, approximate: approximate);
}
