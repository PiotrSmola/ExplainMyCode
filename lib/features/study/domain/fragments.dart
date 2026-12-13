/// Finds study-sized fragments in any text file. Language specific rules are
/// heuristics; when they find nothing, plain paragraphs are used.
library;

import '../../source/domain/language.dart';

const minFragmentLines = 4;
const maxFragmentLines = 30;

enum FragmentKind {
  function,
  classLike,
  block,
  section,
  configBlock,
  paragraph,
  manual,
}

/// How the boundaries were recognized.
enum Recognition { text, heuristic, parser, manual }

class Fragment {
  const Fragment({
    required this.startLine,
    required this.endLine,
    required this.label,
    required this.kind,
    required this.recognition,
    this.headerLines = 1,
  });

  /// 1-based, inclusive.
  final int startLine;
  final int endLine;
  final String label;
  final FragmentKind kind;
  final Recognition recognition;

  /// Lines at the top that form the signature, heading or key.
  final int headerLines;

  int get length => endLine - startLine + 1;

  bool overlaps(Fragment other) =>
      startLine <= other.endLine && other.startLine <= endLine;

  @override
  String toString() => 'Fragment($startLine-$endLine $kind "$label")';
}

/// One file prepared for card generation.
class SourceFile {
  SourceFile({required this.path, required this.language, required this.lines});

  final String path;
  final Language language;
  final List<String> lines;

  String line(int number) => lines[number - 1];

  List<String> range(int start, int end) => lines.sublist(start - 1, end);
}

/// Boundary between a file and language specific fragment rules. A parser
/// based implementation can replace a heuristic one for a language.
abstract interface class CodeAdapter {
  List<Fragment> fragments(SourceFile file);
}

List<Fragment> findFragments(SourceFile file, {CodeAdapter? override}) {
  final adapter = override ?? adapterFor(file.language);
  final found = _filter(file, adapter.fragments(file));
  if (found.isNotEmpty || adapter is ParagraphAdapter) return found;
  return _filter(file, const ParagraphAdapter().fragments(file));
}

CodeAdapter adapterFor(Language language) => switch (language.family) {
  SyntaxFamily.braces => const BraceAdapter(),
  SyntaxFamily.indentation => const IndentAdapter(),
  SyntaxFamily.markup => const MarkupAdapter(),
  SyntaxFamily.config => ConfigAdapter(language),
  SyntaxFamily.plain => const ParagraphAdapter(),
};

final _importLine = RegExp(
  r'^\s*(import\s|from\s+\S+\s+import\s|#include\s|#import\s|using\s+[\w.]+;|'
  r'package\s+[\w.]+;?\s*$|require\(|require_relative\s|use\s+[\w:\\]+;|'
  r'export\s+\*\s+from\s|part\s+.+;\s*$|library\s*[\w.]*;\s*$)',
);
final _licenseWords = RegExp(
  r'copyright|license|licence|spdx|permission is hereby granted|all rights reserved',
  caseSensitive: false,
);

bool isBlank(String line) => line.trim().isEmpty;

final _punctuationOnly = RegExp(
  r'^[\s{}()\[\];,.:<>/\\*#=+\-`"'
  "'"
  r'|!?]*$',
);

bool isPunctuationOnly(String line) => _punctuationOnly.hasMatch(line);

final _commentStart = RegExp(
  r'^\s*(//|#(?![\[!])|/\*|\*|--|<!--|;|%|"""|'
  "'''"
  r')',
);

bool isCommentLine(String line) => _commentStart.hasMatch(line);

bool isMeaningful(String line) => !isBlank(line) && !isPunctuationOnly(line);

const _hashCommentLanguages = {
  'python',
  'ruby',
  'shell',
  'r',
  'powershell',
  'elixir',
};
const _slashCommentLanguages = {
  'dart',
  'javascript',
  'typescript',
  'java',
  'kotlin',
  'swift',
  'go',
  'rust',
  'c',
  'cpp',
  'csharp',
  'php',
  'scala',
  'groovy',
  'css',
};
const _tripleQuoteLanguages = {
  'python',
  'dart',
  'kotlin',
  'scala',
  'groovy',
  'swift',
  'java',
};
const _backtickLanguages = {'javascript', 'typescript', 'go'};

/// Lines of a code file that hold prose rather than code: comment lines and
/// lines that start inside a block comment or a multi-line string, such as
/// docstrings. 1-based. Cards never hide or analyse them as code.
Set<int> proseLines(SourceFile file) {
  final result = <int>{};
  if (file.language.category != FileCategory.code) return result;
  final id = file.language.id;
  final hashComments = _hashCommentLanguages.contains(id);
  final slashComments = _slashCommentLanguages.contains(id);
  final tripleQuotes = _tripleQuoteLanguages.contains(id);
  final backticks = _backtickLanguages.contains(id);
  var inBlockComment = false;
  String? quote;
  final lines = file.lines;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (inBlockComment || quote != null || isCommentLine(line)) {
      result.add(i + 1);
    }
    var j = 0;
    while (j < line.length) {
      final ch = line[j];
      final next = j + 1 < line.length ? line[j + 1] : '';
      if (inBlockComment) {
        if (ch == '*' && next == '/') {
          inBlockComment = false;
          j += 2;
          continue;
        }
        j++;
        continue;
      }
      if (quote != null) {
        if (ch == r'\') {
          j += 2;
          continue;
        }
        if (line.startsWith(quote, j)) {
          j += quote.length;
          quote = null;
          continue;
        }
        j++;
        continue;
      }
      if (hashComments && ch == '#') break;
      if (slashComments && ch == '/' && next == '/') break;
      if (slashComments && ch == '/' && next == '*') {
        inBlockComment = true;
        j += 2;
        continue;
      }
      if (ch == '"' || ch == "'" || ch == '`') {
        if (tripleQuotes && ch != '`' && line.startsWith(ch * 3, j)) {
          quote = ch * 3;
          j += 3;
          continue;
        }
        if (ch == '`' && backticks) {
          quote = '`';
          j++;
          continue;
        }
        // A one-line string: skip to its closing quote.
        var k = j + 1;
        while (k < line.length && line[k] != ch) {
          if (line[k] == r'\') k++;
          k++;
        }
        j = k + 1;
        continue;
      }
      j++;
    }
  }
  return result;
}

List<Fragment> _filter(SourceFile file, List<Fragment> fragments) {
  final code = file.language.category == FileCategory.code;
  return fragments.where((f) {
    final lines = file.range(f.startLine, f.endLine);
    final meaningful = lines.where(isMeaningful).toList();
    if (meaningful.length < 3) return false;
    final imports = meaningful.where(_importLine.hasMatch).length;
    if (imports * 2 > meaningful.length) return false;
    if (code && meaningful.every(isCommentLine)) return false;
    if (f.startLine <= 3 &&
        meaningful.take(6).every(isCommentLine) &&
        lines.any(_licenseWords.hasMatch)) {
      return false;
    }
    return true;
  }).toList();
}

String _labelOf(String line) {
  var label = line.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (label.startsWith('}')) label = label.substring(1).trim();
  if (label.endsWith('{')) label = label.substring(0, label.length - 1).trim();
  if (label.endsWith(':') && !label.startsWith('#')) {
    label = label.substring(0, label.length - 1).trim();
  }
  return label.length > 90 ? '${label.substring(0, 89)}…' : label;
}

/// Picks non-overlapping fragments, preferring the outermost one that fits.
List<Fragment> _selectNonOverlapping(List<Fragment> candidates) {
  final sorted = [...candidates]
    ..sort((a, b) {
      final byStart = a.startLine.compareTo(b.startLine);
      return byStart != 0 ? byStart : b.length.compareTo(a.length);
    });
  final accepted = <Fragment>[];
  for (final c in sorted) {
    if (accepted.every((a) => !a.overlaps(c))) accepted.add(c);
  }
  return accepted;
}

bool _fits(int length) =>
    length >= minFragmentLines && length <= maxFragmentLines;

// ---------------------------------------------------------------------------
// Brace languages: Dart, JavaScript, Java, Kotlin, C, Go, Rust, ...

final _controlHeader = RegExp(
  r'^\s*(\}\s*)?(if|else|for|foreach|while|switch|try|catch|finally|do|when|'
  r'match|loop|unsafe|select|case|default|synchronized|using|lock|with)\b',
);
final _classHeader = RegExp(
  r'\b(class|interface|enum|struct|trait|impl|object|extension|mixin|record|'
  r'namespace|module|protocol|union)\b',
);
final _accessorHeader = RegExp(
  r'^\s*(get|set|init|static|var|val|let|constructor)\b',
);
final _dataHeader = RegExp(r'(([^>]|^)=|:|\(|,|return)\s*\{\s*$|^\s*\{\s*$');
final _annotation = RegExp(r'^\s*(@\w|#\[|\[\w[\w.]*(\(.*\))?\]\s*$)');

class BraceRange {
  BraceRange(this.open, this.close);

  final int open;
  final int close;
}

/// Matches braces while skipping strings and comments. Returns 1-based
/// ranges of opening and closing lines.
List<BraceRange> braceRanges(List<String> lines) {
  final ranges = <BraceRange>[];
  final stack = <int>[];
  var inBlockComment = false;
  String? quote;
  var tripleQuote = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    var j = 0;
    while (j < line.length) {
      final ch = line[j];
      final next = j + 1 < line.length ? line[j + 1] : '';
      if (inBlockComment) {
        if (ch == '*' && next == '/') {
          inBlockComment = false;
          j += 2;
          continue;
        }
        j++;
        continue;
      }
      if (quote != null) {
        if (ch == r'\') {
          j += 2;
          continue;
        }
        if (tripleQuote) {
          if (line.startsWith(quote * 3, j)) {
            quote = null;
            tripleQuote = false;
            j += 3;
            continue;
          }
        } else if (ch == quote) {
          quote = null;
        }
        j++;
        continue;
      }
      if (ch == '/' && next == '/') break;
      if (ch == '/' && next == '*') {
        inBlockComment = true;
        j += 2;
        continue;
      }
      if (ch == '"' || ch == "'" || ch == '`') {
        if (line.startsWith(ch * 3, j)) {
          quote = ch;
          tripleQuote = true;
          j += 3;
          continue;
        }
        quote = ch;
        j++;
        continue;
      }
      if (ch == '{') stack.add(i + 1);
      if (ch == '}' && stack.isNotEmpty) {
        ranges.add(BraceRange(stack.removeLast(), i + 1));
      }
      j++;
    }
    // Single-quoted strings do not span lines (template literals may).
    if (quote != null && !tripleQuote && quote != '`') quote = null;
  }
  return ranges;
}

/// Opening minus closing parentheses outside strings and line comments.
int _parenBalance(String line) {
  var balance = 0;
  String? quote;
  for (var j = 0; j < line.length; j++) {
    final ch = line[j];
    if (quote != null) {
      if (ch == r'\') {
        j++;
      } else if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == '/' && j + 1 < line.length && line[j + 1] == '/') break;
    if (ch == '"' || ch == "'" || ch == '`') {
      quote = ch;
    } else if (ch == '(') {
      balance++;
    } else if (ch == ')') {
      balance--;
    }
  }
  return balance;
}

final _braceContinuation = RegExp(r'^\s*\}\s*(else|catch|finally|on\s)');

/// Joins `} else {`, `} catch` and `} finally` parts with the statement they
/// continue, so a card shows the whole `if` or `try`, when it still fits.
List<(int, int, String)> _mergeChains(
  List<String> lines,
  List<(int, int, String)> blocks,
) {
  final sorted = [...blocks]..sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(int, int, String)>[];
  for (final b in sorted) {
    if (_braceContinuation.hasMatch(lines[b.$1 - 1])) {
      final i = merged.lastIndexWhere((m) => m.$2 == b.$1);
      if (i >= 0 && b.$2 - merged[i].$1 + 1 <= maxFragmentLines) {
        merged[i] = (merged[i].$1, b.$2, merged[i].$3);
        continue;
      }
    }
    merged.add(b);
  }
  return merged;
}

class BraceAdapter implements CodeAdapter {
  const BraceAdapter();

  @override
  List<Fragment> fragments(SourceFile file) {
    final lines = file.lines;
    final functions = <Fragment>[];
    final classes = <Fragment>[];
    final longFunctions = <(int, int, String)>[];
    final blocks = <(int, int, String)>[];
    for (final r in braceRanges(lines)) {
      if (r.close == r.open) continue;
      var headerLine = r.open;
      var header = lines[headerLine - 1];
      if (header.trim() == '{' && headerLine > 1) {
        var k = headerLine - 1;
        while (k > 1 && isBlank(lines[k - 1])) {
          k--;
        }
        headerLine = k;
        header = lines[k - 1];
      }
      // Multi-line signatures: walk back while the previous line continues
      // a parameter list or a parenthesis is still open.
      var start = headerLine;
      var balance = _parenBalance(header);
      while (start > 1 && headerLine - start < 30) {
        final prev = lines[start - 2].trimRight();
        if (balance < 0 || prev.endsWith(',') || prev.endsWith('(')) {
          start--;
          balance += _parenBalance(prev);
        } else {
          break;
        }
      }
      while (start > 1 && _annotation.hasMatch(lines[start - 2])) {
        start--;
      }
      final signature = lines.sublist(start - 1, headerLine).join(' ');
      final length = r.close - start + 1;
      final label = _labelOf(signature);
      final headerCount = headerLine - start + 1;
      if (_controlHeader.hasMatch(header) ||
          _controlHeader.hasMatch(lines[start - 1])) {
        blocks.add((start, r.close, label));
        continue;
      }
      if (_classHeader.hasMatch(signature) && !signature.contains('=>')) {
        if (_fits(length)) {
          classes.add(
            Fragment(
              startLine: start,
              endLine: r.close,
              label: label,
              kind: FragmentKind.classLike,
              recognition: Recognition.heuristic,
              headerLines: headerCount,
            ),
          );
        }
        continue;
      }
      // `constructor ({` opens a destructured parameter, not the body.
      final looksLikeFunction =
          signature.contains('(') &&
              !_dataHeader.hasMatch(header.trimRight()) ||
          _accessorHeader.hasMatch(header) &&
              !header.trimRight().endsWith('({');
      if (!looksLikeFunction) continue;
      if (_fits(length)) {
        functions.add(
          Fragment(
            startLine: start,
            endLine: r.close,
            label: label,
            kind: FragmentKind.function,
            recognition: Recognition.heuristic,
            headerLines: headerCount,
          ),
        );
      } else if (length > maxFragmentLines) {
        longFunctions.add((start, r.close, label));
      }
    }

    final inner = <Fragment>[];
    for (final (start, end, label) in _mergeChains(lines, blocks)) {
      final owner = longFunctions
          .where((f) => f.$1 < start && f.$2 >= end)
          .fold<(int, int, String)?>(
            null,
            (best, f) => best == null || f.$1 > best.$1 ? f : best,
          );
      final length = end - start + 1;
      if (owner != null && _fits(length)) {
        inner.add(
          Fragment(
            startLine: start,
            endLine: end,
            label: label,
            kind: FragmentKind.block,
            recognition: Recognition.heuristic,
          ),
        );
      }
    }
    final chosen = _selectNonOverlapping([...functions, ...inner]);
    for (final c in classes) {
      if (chosen.every((f) => !f.overlaps(c))) chosen.add(c);
    }
    chosen.sort((a, b) => a.startLine.compareTo(b.startLine));
    return chosen;
  }
}

// ---------------------------------------------------------------------------
// Indentation languages: Python.

final _pyDef = RegExp(r'^(\s*)(async\s+def|def|class)\s+(\w+)');
final _pyBlock = RegExp(
  r'^(\s*)(if|elif|else|for|while|with|try|except|finally|match|case)\b.*:\s*(#.*)?$',
);

int _indentOf(String line) => line.length - line.trimLeft().length;

const _pyContinuation = {'elif', 'else', 'except', 'finally'};
final _pyClause = RegExp(r'^(\s*)(elif|else|except|finally)\b.*:\s*(#.*)?$');

class IndentAdapter implements CodeAdapter {
  const IndentAdapter();

  /// Extends a statement over its `elif`, `else`, `except` and `finally`
  /// clauses while the whole statement fits in one card.
  int _chainEnd(List<String> lines, int end, int indent, int start) {
    var result = end;
    var k = result;
    while (true) {
      while (k < lines.length && isBlank(lines[k])) {
        k++;
      }
      if (k >= lines.length) break;
      final clause = _pyClause.firstMatch(lines[k]);
      if (clause == null || _indentOf(lines[k]) != indent) break;
      final clauseEnd = _suiteEnd(lines, k + 1, indent);
      if (clauseEnd - start + 1 > maxFragmentLines) break;
      result = clauseEnd;
      k = result;
    }
    return result;
  }

  /// End line of the suite that starts after [start] (1-based).
  int _suiteEnd(List<String> lines, int start, int indent) {
    var end = start;
    String? openQuote;
    for (var i = start; i < lines.length; i++) {
      final line = lines[i];
      if (openQuote != null) {
        end = i + 1;
        if (line.contains(openQuote)) openQuote = null;
        continue;
      }
      if (isBlank(line)) continue;
      if (_indentOf(line) <= indent) break;
      end = i + 1;
      for (final q in const ['"""', "'''"]) {
        if (q.allMatches(line).length.isOdd) openQuote = q;
      }
    }
    return end;
  }

  @override
  List<Fragment> fragments(SourceFile file) {
    final lines = file.lines;
    final defs = <Fragment>[];
    final longDefs = <(int, int)>[];
    final blocks = <Fragment>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final def = _pyDef.firstMatch(line);
      final block = def == null ? _pyBlock.firstMatch(line) : null;
      if (def == null && block == null) continue;
      final indent = _indentOf(line);
      var header = i + 1;
      // Signatures may span lines until the colon.
      while (header < lines.length &&
          def != null &&
          !lines[header - 1].trimRight().endsWith(':') &&
          header - i < 30) {
        header++;
      }
      if (block != null && _pyContinuation.contains(block.group(2))) {
        // Part of an earlier statement, joined to it below when it fits.
        continue;
      }
      var end = _suiteEnd(lines, header, indent);
      if (block != null) end = _chainEnd(lines, end, indent, i + 1);
      var start = i + 1;
      while (start > 1 &&
          lines[start - 2].trimLeft().startsWith('@') &&
          _indentOf(lines[start - 2]) == indent) {
        start--;
      }
      final length = end - start + 1;
      final label = _labelOf(lines.sublist(i, header).join(' '));
      if (def != null) {
        final isClass = def.group(2) == 'class';
        if (_fits(length)) {
          defs.add(
            Fragment(
              startLine: start,
              endLine: end,
              label: label,
              kind: isClass ? FragmentKind.classLike : FragmentKind.function,
              recognition: Recognition.heuristic,
              headerLines: header - start + 1,
            ),
          );
        } else if (length > maxFragmentLines && !isClass) {
          longDefs.add((start, end));
        }
      } else if (_fits(length)) {
        blocks.add(
          Fragment(
            startLine: start,
            endLine: end,
            label: label,
            kind: FragmentKind.block,
            recognition: Recognition.heuristic,
          ),
        );
      }
    }
    final innerBlocks = blocks.where(
      (b) => longDefs.any((d) => d.$1 < b.startLine && d.$2 >= b.endLine),
    );
    final functions = defs.where((d) => d.kind == FragmentKind.function);
    final chosen = _selectNonOverlapping([...functions, ...innerBlocks]);
    for (final c in defs.where((d) => d.kind == FragmentKind.classLike)) {
      if (chosen.every((f) => !f.overlaps(c))) chosen.add(c);
    }
    chosen.sort((a, b) => a.startLine.compareTo(b.startLine));
    return chosen;
  }
}

// ---------------------------------------------------------------------------
// Documentation: Markdown, reStructuredText, AsciiDoc.

final _mdHeading = RegExp(r'^\s{0,3}(#{1,6})\s+(.+?)\s*#*\s*$');
final _adocHeading = RegExp(r'^(={1,6})\s+(.+)$');
final _underline = RegExp(r'^\s*([=\-~^"*+#])\1{2,}\s*$');

class MarkupAdapter implements CodeAdapter {
  const MarkupAdapter();

  @override
  List<Fragment> fragments(SourceFile file) {
    final lines = file.lines;
    final headings = <(int, String)>[];
    var inFence = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final md = _mdHeading.firstMatch(line) ?? _adocHeading.firstMatch(line);
      if (md != null) {
        headings.add((i + 1, md.group(2)!.trim()));
        continue;
      }
      if (i + 1 < lines.length &&
          isMeaningful(line) &&
          _underline.hasMatch(lines[i + 1]) &&
          lines[i + 1].trim().length >= line.trim().length) {
        headings.add((i + 1, line.trim()));
        i++;
      }
    }
    final fragments = <Fragment>[];
    for (var h = 0; h < headings.length; h++) {
      final (start, title) = headings[h];
      final nextStart = h + 1 < headings.length
          ? headings[h + 1].$1
          : lines.length + 1;
      var end = nextStart - 1;
      while (end > start && isBlank(lines[end - 1])) {
        end--;
      }
      if (end - start + 1 > maxFragmentLines) {
        // Cut at the last paragraph break that keeps the section readable.
        var cut = start + maxFragmentLines - 1;
        for (var k = cut; k > start + minFragmentLines; k--) {
          if (isBlank(lines[k - 1])) {
            cut = k - 1;
            break;
          }
        }
        end = cut;
      }
      final headerLines =
          start < lines.length && _underline.hasMatch(lines[start]) ? 2 : 1;
      if (end - start + 1 < minFragmentLines) continue;
      fragments.add(
        Fragment(
          startLine: start,
          endLine: end,
          label: title.length > 90 ? '${title.substring(0, 89)}…' : title,
          kind: FragmentKind.section,
          recognition: Recognition.heuristic,
          headerLines: headerLines,
        ),
      );
    }
    return fragments;
  }
}

// ---------------------------------------------------------------------------
// Configuration: YAML, TOML, INI, JSON, ignore rules, properties.

final _iniSection = RegExp(r'^\s*\[[^\]]+\]\s*(#.*)?$');
final _yamlTopKey = RegExp(r'''^[A-Za-z0-9_."'\-/$]+\s*:''');

class ConfigAdapter implements CodeAdapter {
  const ConfigAdapter(this.language);

  final Language language;

  @override
  List<Fragment> fragments(SourceFile file) {
    final lines = file.lines;
    switch (language.id) {
      case 'json':
        return _json(file);
      case 'toml' || 'ini':
        return _sections(lines, (l) => _iniSection.hasMatch(l));
      case 'yaml':
        final keyed = _sections(
          lines,
          (l) => _yamlTopKey.hasMatch(l) && !l.startsWith(' '),
          includeLeadingComments: true,
        );
        if (keyed.isNotEmpty) return keyed;
    }
    return _paragraphs(lines, FragmentKind.configBlock);
  }

  List<Fragment> _json(SourceFile file) {
    final lines = file.lines;
    final result = <Fragment>[];
    for (final r in braceRanges(lines)) {
      final header = lines[r.open - 1];
      final length = r.close - r.open + 1;
      if (!header.contains(':') || !_fits(length)) continue;
      result.add(
        Fragment(
          startLine: r.open,
          endLine: r.close,
          label: _labelOf(header),
          kind: FragmentKind.configBlock,
          recognition: Recognition.heuristic,
        ),
      );
    }
    final chosen = _selectNonOverlapping(result);
    return chosen.isEmpty
        ? _paragraphs(lines, FragmentKind.configBlock)
        : chosen;
  }

  List<Fragment> _sections(
    List<String> lines,
    bool Function(String) isHeader, {
    bool includeLeadingComments = false,
  }) {
    final starts = <int>[];
    for (var i = 0; i < lines.length; i++) {
      if (isHeader(lines[i])) starts.add(i + 1);
    }
    final result = <Fragment>[];
    for (var s = 0; s < starts.length; s++) {
      var start = starts[s];
      var end = s + 1 < starts.length ? starts[s + 1] - 1 : lines.length;
      if (includeLeadingComments) {
        while (start > 1 && lines[start - 2].trimLeft().startsWith('#')) {
          start--;
        }
      }
      while (end > start &&
          (isBlank(lines[end - 1]) ||
              (s + 1 < starts.length &&
                  lines[end - 1].trimLeft().startsWith('#')))) {
        end--;
      }
      final length = end - start + 1;
      final header = starts[s];
      if (length > maxFragmentLines) {
        end = start + maxFragmentLines - 1;
      } else if (length < minFragmentLines) {
        continue;
      }
      result.add(
        Fragment(
          startLine: start,
          endLine: end,
          label: _labelOf(lines[header - 1]),
          kind: FragmentKind.configBlock,
          recognition: Recognition.heuristic,
          headerLines: header - start + 1,
        ),
      );
    }
    return result;
  }
}

// ---------------------------------------------------------------------------
// Plain text and fallback for anything unrecognized.

class ParagraphAdapter implements CodeAdapter {
  const ParagraphAdapter();

  @override
  List<Fragment> fragments(SourceFile file) =>
      _paragraphs(file.lines, FragmentKind.paragraph);
}

List<Fragment> _paragraphs(List<String> lines, FragmentKind kind) {
  final groups = <(int, int)>[];
  int? start;
  for (var i = 0; i < lines.length; i++) {
    if (isBlank(lines[i])) {
      if (start != null) groups.add((start, i));
      start = null;
    } else {
      start ??= i + 1;
    }
  }
  if (start != null) groups.add((start, lines.length));

  // Merge short neighbours so that small groups still form a fragment.
  final merged = <(int, int)>[];
  for (final g in groups) {
    if (merged.isNotEmpty) {
      final last = merged.last;
      final lastLength = last.$2 - last.$1 + 1;
      final combined = g.$2 - last.$1 + 1;
      if (lastLength < minFragmentLines && combined <= maxFragmentLines) {
        merged[merged.length - 1] = (last.$1, g.$2);
        continue;
      }
    }
    merged.add(g);
  }

  final result = <Fragment>[];
  for (final (s, e) in merged) {
    var from = s;
    while (from <= e) {
      var to = e;
      if (to - from + 1 > maxFragmentLines) to = from + 14;
      if (e - to < minFragmentLines && e - from + 1 <= maxFragmentLines) to = e;
      if (to - from + 1 >= minFragmentLines) {
        final first = lines
            .sublist(from - 1, to)
            .firstWhere(isMeaningful, orElse: () => lines[from - 1]);
        result.add(
          Fragment(
            startLine: from,
            endLine: to,
            label: _labelOf(first),
            kind: kind,
            recognition: Recognition.text,
          ),
        );
      }
      from = to + 1;
    }
  }
  return result;
}
