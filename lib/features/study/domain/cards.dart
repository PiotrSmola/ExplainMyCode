/// Turns fragments into study cards. Everything happens on the device from
/// the text alone; no code is executed and no model is used.
library;

import 'dart:convert';

import '../../../core/hash.dart';
import '../../source/domain/language.dart';
import '../../changes/domain/line_diff.dart';
import 'fragments.dart';

/// Bumped when generation rules change in a way that alters cards.
const generatorVersion = 2;

enum CardKind {
  /// Recall a hidden line.
  recall,

  /// Predict what a fragment does from its signature or heading.
  explain,

  /// Recall the condition that changes behaviour.
  condition,

  /// Find which part of the file contains a line.
  locate,

  /// Summarize a documentation section from its heading.
  section,

  /// Explain how a change between versions alters behaviour.
  change,
}

/// Self-check prompts shown after the answer is revealed.
enum HintKind {
  returns,
  branches,
  loops,
  errors,
  throws,
  async,
  calls,
  state,
  conditionChanged,
  valueChanged,
  errorHandlingChanged,
  returnChanged,
  callsChanged,
  removedOnly,
  addedOnly,
}

class Hint {
  const Hint(this.kind, {this.count = 0, this.names = const []});

  factory Hint.fromJson(Map<String, Object?> json) => Hint(
    HintKind.values.byName(json['k']! as String),
    count: (json['n'] as int?) ?? 0,
    names: [...((json['s'] as List?) ?? const []).cast<String>()],
  );

  final HintKind kind;
  final int count;
  final List<String> names;

  Map<String, Object?> toJson() => {
    'k': kind.name,
    if (count > 0) 'n': count,
    if (names.isNotEmpty) 's': names,
  };
}

/// Details of a card stored as JSON next to its position.
class CardPayload {
  const CardPayload({
    required this.label,
    required this.fragmentKind,
    required this.recognition,
    required this.languageId,
    this.masked = const [],
    this.maskStart,
    this.maskEnd,
    this.visibleLines = 0,
    this.probeLine,
    this.choices = const [],
    this.answer,
    this.hints = const [],
    this.before = const [],
    this.beforeStart,
    this.changedOld = const [],
    this.changedNew = const [],
  });

  factory CardPayload.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    return CardPayload(
      label: json['label']! as String,
      fragmentKind: FragmentKind.values.byName(json['fk']! as String),
      recognition: Recognition.values.byName(json['rec']! as String),
      languageId: json['lang']! as String,
      masked: [...((json['masked'] as List?) ?? const []).cast<int>()],
      maskStart: json['ms'] as int?,
      maskEnd: json['me'] as int?,
      visibleLines: (json['vis'] as int?) ?? 0,
      probeLine: json['probe'] as int?,
      choices: [...((json['choices'] as List?) ?? const []).cast<String>()],
      answer: json['answer'] as int?,
      hints: [
        for (final h in (json['hints'] as List?) ?? const [])
          Hint.fromJson(h as Map<String, Object?>),
      ],
      before: [...((json['before'] as List?) ?? const []).cast<String>()],
      beforeStart: json['bs'] as int?,
      changedOld: [...((json['co'] as List?) ?? const []).cast<int>()],
      changedNew: [...((json['cn'] as List?) ?? const []).cast<int>()],
    );
  }

  final String label;
  final FragmentKind fragmentKind;
  final Recognition recognition;
  final String languageId;

  /// Absolute line numbers hidden until the answer is revealed.
  final List<int> masked;

  /// Column range hidden within the single masked line, for conditions.
  final int? maskStart;
  final int? maskEnd;

  /// Lines from the start of the fragment shown before revealing.
  final int visibleLines;

  /// Line shown in a locate card.
  final int? probeLine;
  final List<String> choices;
  final int? answer;
  final List<Hint> hints;

  /// Previous text of a changed part, kept in the card so it stays readable
  /// after the old version is removed from the cache.
  final List<String> before;
  final int? beforeStart;

  /// Changed line numbers in the old and in the new version.
  final List<int> changedOld;
  final List<int> changedNew;

  String toJson() => jsonEncode({
    'label': label,
    'fk': fragmentKind.name,
    'rec': recognition.name,
    'lang': languageId,
    if (masked.isNotEmpty) 'masked': masked,
    'ms': ?maskStart,
    'me': ?maskEnd,
    if (visibleLines > 0) 'vis': visibleLines,
    'probe': ?probeLine,
    if (choices.isNotEmpty) 'choices': choices,
    'answer': ?answer,
    if (hints.isNotEmpty) 'hints': [for (final h in hints) h.toJson()],
    if (before.isNotEmpty) 'before': before,
    'bs': ?beforeStart,
    if (changedOld.isNotEmpty) 'co': changedOld,
    if (changedNew.isNotEmpty) 'cn': changedNew,
  });
}

class CardDraft {
  const CardDraft({
    required this.cardId,
    required this.kind,
    required this.path,
    required this.startLine,
    required this.endLine,
    required this.fragmentHash,
    required this.payload,
  });

  final String cardId;
  final CardKind kind;
  final String path;
  final int startLine;
  final int endLine;

  /// Same content and task give the same hash, wherever they appear.
  final String fragmentHash;
  final CardPayload payload;
}

String normalizeFragment(List<String> lines) =>
    lines.map((l) => l.trimRight()).join('\n').trim();

final _returns = RegExp(r'\b(return|yield)\b');
final _branches = RegExp(
  r'\b(if|elif|else if|unless|switch|case|match|when|guard)\b|\s\?\s.+\s:\s',
);
final _loops = RegExp(
  r'\b(for|foreach|while|until|loop|do)\b|\.(forEach|map|filter|reduce|each)\s*\(',
);
final _errors = RegExp(
  r'\b(try|catch|except|finally|rescue|ensure|on \w+ catch)\b',
);
final _throws = RegExp(r'\b(throw|throws|raise|panic!?|rethrow)\b');
final _async = RegExp(
  r'\b(await|async|yield|Future|Promise|suspend|go\s+func)\b',
);
final _state = RegExp(r'\b(this|self)\.\w+\s*(=[^=]|\+=|-=|\+\+|--)');
final _assignment = RegExp(r'[^=!<>]=[^=>]');
final _call = RegExp(r'\b([A-Za-z_]\w{2,})\s*\(');

/// Opening minus closing brackets, ignoring quoted text.
int _bracketDepth(String line) {
  var depth = 0;
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote != null) {
      if (ch == r'\') {
        i++;
      } else if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == '"' || ch == "'" || ch == '`') {
      quote = ch;
    } else if ('([{'.contains(ch)) {
      depth++;
    } else if (')]}'.contains(ch)) {
      depth--;
    }
  }
  return depth;
}

/// A line that does not end a statement: list items, open brackets,
/// explicit continuations and trailing operators.
final _openEnd = RegExp(r'(,|\(|\[|\\|&&|\|\||\+|\band|\bor)$');
final _conditionLine = RegExp(
  r'^\s*(\}\s*)?(if|elif|else\s+if|while|unless|guard|when)\b',
);
const _notCalls = {
  'if',
  'for',
  'while',
  'switch',
  'catch',
  'return',
  'print',
  'elif',
  'def',
  'function',
  'func',
  'fun',
  'super',
  'this',
  'self',
  'await',
  'async',
  'with',
  'assert',
  'typeof',
  'sizeof',
  'new',
  'throw',
  'raise',
  'yield',
  'lambda',
  'except',
  'when',
  'match',
  'case',
  'not',
  'and',
  'len',
  'str',
  'int',
  'isinstance',
  'List',
  'Map',
  'Set',
  'String',
  'void',
};

/// Builds all cards for one file. The result is deterministic for the same
/// text, path and repository.
class CardGenerator {
  const CardGenerator();

  List<CardDraft> generate(
    SourceFile file, {
    required int repoId,
    List<Fragment>? fragments,
  }) {
    final found = fragments ?? findFragments(file);
    final drafts = <CardDraft>[];
    final category = file.language.category;
    final prose = proseLines(file);
    final counts = _lineCounts(file);
    for (final f in found) {
      final lines = file.range(f.startLine, f.endLine);
      final hash = fnv64(normalizeFragment(lines));
      CardDraft draft(
        CardKind kind,
        CardPayload payload, [
        String variant = '',
      ]) {
        final contentKey = fnv64('${kind.name}|$hash|$variant');
        return CardDraft(
          cardId: fnv64('$repoId|${file.path}|$contentKey'),
          kind: kind,
          path: file.path,
          startLine: f.startLine,
          endLine: f.endLine,
          fragmentHash: contentKey,
          payload: payload,
        );
      }

      CardPayload base({
        List<int> masked = const [],
        int? maskStart,
        int? maskEnd,
        int visibleLines = 0,
        List<Hint> hints = const [],
      }) => CardPayload(
        label: f.label,
        fragmentKind: f.kind,
        recognition: f.recognition,
        languageId: file.language.id,
        masked: masked,
        maskStart: maskStart,
        maskEnd: maskEnd,
        visibleLines: visibleLines,
        hints: hints,
      );

      if (f.kind == FragmentKind.section) {
        drafts.add(draft(CardKind.section, base(visibleLines: f.headerLines)));
        continue;
      }

      final condition = category == FileCategory.code
          ? _conditionMask(file, f, prose)
          : null;
      if (condition != null) {
        final (line, startCol, endCol) = condition;
        drafts.add(
          draft(
            CardKind.condition,
            base(masked: [line], maskStart: startCol, maskEnd: endCol),
            '${line - f.startLine}',
          ),
        );
      }

      final recallLine = _recallLine(
        file,
        f,
        prose,
        counts,
        avoid: condition?.$1,
      );
      if (recallLine != null) {
        drafts.add(
          draft(
            CardKind.recall,
            base(masked: _statementLines(file, f, recallLine)),
            '${recallLine - f.startLine}',
          ),
        );
      }

      final bodyLines = lines.skip(f.headerLines).where(isMeaningful).length;
      final explainable =
          f.kind != FragmentKind.block && f.kind != FragmentKind.paragraph ||
          category != FileCategory.code;
      if (explainable && bodyLines >= 3) {
        drafts.add(
          draft(
            CardKind.explain,
            base(
              visibleLines: f.headerLines,
              hints: category == FileCategory.code
                  ? _hints([
                      for (
                        var n = f.startLine + f.headerLines;
                        n <= f.endLine;
                        n++
                      )
                        if (!prose.contains(n)) file.line(n),
                    ])
                  : const [],
            ),
          ),
        );
      }
    }
    drafts.addAll(_locateCards(file, found, repoId, counts));
    return drafts;
  }

  /// How often each trimmed line occurs in the file. Counted once per file,
  /// because a count per fragment made large files quadratic.
  Map<String, int> _lineCounts(SourceFile file) {
    final counts = <String, int>{};
    for (final l in file.lines) {
      final key = l.trim();
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  /// Chooses an informative, unique line inside the fragment body. Returns
  /// null when no line is worth recalling, rather than asking for trivia.
  int? _recallLine(
    SourceFile file,
    Fragment f,
    Set<int> prose,
    Map<String, int> counts, {
    int? avoid,
  }) {
    final lines = file.range(f.startLine, f.endLine);
    final code = file.language.category == FileCategory.code;
    int? best;
    var bestScore = -1 << 30;
    var bestRaw = 0;
    final random = SeededRandom('${file.path}|${f.startLine}|recall');
    String previous = '';
    for (var i = f.headerLines; i < lines.length; i++) {
      final number = f.startLine + i;
      final line = lines[i];
      final trimmed = line.trim();
      final before = previous;
      if (trimmed.isNotEmpty && !prose.contains(number)) previous = trimmed;
      if (number == avoid) continue;
      if (trimmed.length < 6 || trimmed.length > 160) continue;
      if (!isMeaningful(line)) continue;
      if (code && (prose.contains(number) || isCommentLine(line))) continue;
      if ((counts[trimmed] ?? 0) > 1) continue;
      var raw = 0;
      if (_returns.hasMatch(trimmed)) raw += 3;
      if (_assignment.hasMatch(trimmed)) raw += 2;
      if (trimmed.contains('(')) raw += 1;
      if (trimmed.length >= 15 && trimmed.length <= 90) raw += 2;
      if (_conditionLine.hasMatch(trimmed)) raw -= 1;
      if (i == lines.length - 1 && isPunctuationOnly(trimmed)) raw -= 5;
      // Items of a list and parts of a longer expression are trivia.
      if (code && _openEnd.hasMatch(trimmed)) raw -= 4;
      if (code && _openEnd.hasMatch(before)) raw -= 4;
      final score = raw * 8 + random.nextInt(8);
      if (score > bestScore) {
        bestScore = score;
        bestRaw = raw;
        best = number;
      }
    }
    return bestRaw > 0 ? best : null;
  }

  /// The chosen line and the lines that continue its statement, so that a
  /// card never hides only half of an expression. At most four lines.
  List<int> _statementLines(SourceFile file, Fragment f, int first) {
    final result = [first];
    var depth = _bracketDepth(file.line(first));
    var open = _openEnd.hasMatch(file.line(first).trim());
    var n = first + 1;
    while ((depth > 0 || open) && n <= f.endLine && result.length < 4) {
      final line = file.line(n);
      result.add(n);
      depth += _bracketDepth(line);
      open = _openEnd.hasMatch(line.trim());
      n++;
    }
    return result;
  }

  /// Finds a condition inside the body and returns the column range of its
  /// expression: `if (here) {`, `if here:`, `while here {`.
  (int, int, int)? _conditionMask(SourceFile file, Fragment f, Set<int> prose) {
    for (var n = f.startLine + f.headerLines; n <= f.endLine; n++) {
      if (prose.contains(n)) continue;
      final line = file.line(n);
      final m = _conditionLine.firstMatch(line);
      if (m == null) continue;
      var start = m.end;
      while (start < line.length && line[start] == ' ') {
        start++;
      }
      int end;
      if (start < line.length && line[start] == '(') {
        var depth = 0;
        end = -1;
        for (var i = start; i < line.length; i++) {
          if (line[i] == '(') depth++;
          if (line[i] == ')') {
            depth--;
            if (depth == 0) {
              end = i + 1;
              break;
            }
          }
        }
        if (end < 0) continue;
      } else {
        end = line.length;
        final colon = line.lastIndexOf(':');
        final brace = line.lastIndexOf('{');
        if (colon > start) end = colon;
        if (brace > start && brace < end) end = brace;
        while (end > start && line[end - 1] == ' ') {
          end--;
        }
      }
      final expression = line.substring(start, end).trim();
      final inner = expression.startsWith('(') && expression.endsWith(')')
          ? expression.substring(1, expression.length - 1).trim()
          : expression;
      if (inner.length < 3 || inner.length > 140) continue;
      return (n, start, end);
    }
    return null;
  }

  List<Hint> _hints(List<String> body) {
    final code = body.where((l) => !isCommentLine(l)).join('\n');
    final hints = <Hint>[];
    final returns = _returns.allMatches(code).length;
    if (returns > 0) hints.add(Hint(HintKind.returns, count: returns));
    if (_branches.hasMatch(code)) hints.add(const Hint(HintKind.branches));
    if (_loops.hasMatch(code)) hints.add(const Hint(HintKind.loops));
    if (_errors.hasMatch(code)) hints.add(const Hint(HintKind.errors));
    if (_throws.hasMatch(code)) hints.add(const Hint(HintKind.throws));
    if (_async.hasMatch(code)) hints.add(const Hint(HintKind.async));
    if (_state.hasMatch(code)) hints.add(const Hint(HintKind.state));
    final calls = <String>{};
    for (final m in _call.allMatches(code)) {
      final name = m.group(1)!;
      if (!_notCalls.contains(name)) calls.add(name);
      if (calls.length == 3) break;
    }
    if (calls.isNotEmpty) {
      hints.add(Hint(HintKind.calls, names: calls.toList()));
    }
    return hints;
  }

  List<CardDraft> _locateCards(
    SourceFile file,
    List<Fragment> fragments,
    int repoId,
    Map<String, int> counts,
  ) {
    final named = fragments
        .where((f) => f.kind != FragmentKind.paragraph)
        .toList();
    if (named.length < 3) return const [];
    final labels = named.map((f) => f.label).toSet();
    if (labels.length < named.length) return const [];
    final random = SeededRandom('${file.path}|locate');
    final order = random.shuffled(List.generate(named.length, (i) => i));
    final result = <CardDraft>[];
    for (final index in order) {
      if (result.length == 2) break;
      final target = named[index];
      int? probe;
      for (
        var n = target.startLine + target.headerLines;
        n <= target.endLine;
        n++
      ) {
        final t = file.line(n).trim();
        if (t.length >= 12 &&
            t.length <= 120 &&
            counts[t] == 1 &&
            !isCommentLine(file.line(n)) &&
            isMeaningful(t)) {
          probe = n;
          break;
        }
      }
      if (probe == null) continue;
      final others = random
          .shuffled([
            for (final f in named)
              if (f != target) f.label,
          ])
          .take(3);
      final choices = random.shuffled([target.label, ...others]);
      final hash = fnv64('locate|${file.line(probe).trim()}|${target.label}');
      result.add(
        CardDraft(
          cardId: fnv64('$repoId|${file.path}|$hash'),
          kind: CardKind.locate,
          path: file.path,
          startLine: target.startLine,
          endLine: target.endLine,
          fragmentHash: hash,
          payload: CardPayload(
            label: target.label,
            fragmentKind: target.kind,
            recognition: target.recognition,
            languageId: file.language.id,
            probeLine: probe,
            choices: choices,
            answer: choices.indexOf(target.label),
          ),
        ),
      );
    }
    return result;
  }
}

/// A user-selected range that becomes a fragment of its own.
Fragment manualFragment(SourceFile file, int start, int end) {
  final first = file
      .range(start, end)
      .firstWhere(isMeaningful, orElse: () => file.line(start));
  var label = first.trim();
  if (label.length > 90) label = '${label.substring(0, 89)}…';
  return Fragment(
    startLine: start,
    endLine: end,
    label: label,
    kind: FragmentKind.manual,
    recognition: Recognition.manual,
  );
}

/// Language of a file, honoring a user override.
Language effectiveLanguage(String path, String? override) =>
    override == null ? detectLanguage(path) : languageById(override);

// Change cards

final _commentOnly = RegExp(r'^\s*(//|#|/?\*|--|;|<!--|$)');

bool _meaningfulChange(Iterable<String> lines) =>
    lines.any((l) => !_commentOnly.hasMatch(l));

final _literal = RegExp(r'''\b\d+(\.\d+)?\b|'[^']*'|"[^"]*"''');

const _keywords = {
  'if',
  'for',
  'while',
  'switch',
  'catch',
  'return',
  'function',
  'elif',
  'print',
  'super',
  'this',
  'new',
};

/// Self-check prompts for a change, from the removed and added lines.
List<Hint> changeHints(List<String> removed, List<String> added) {
  bool any(List<String> lines, RegExp re) => lines.any(re.hasMatch);
  final hints = <Hint>[];
  if (removed.isEmpty) hints.add(const Hint(HintKind.addedOnly));
  if (added.isEmpty) hints.add(const Hint(HintKind.removedOnly));
  if (any(removed, _branches) || any(added, _branches)) {
    hints.add(const Hint(HintKind.conditionChanged));
  }
  if (any(removed, _returns) || any(added, _returns)) {
    hints.add(const Hint(HintKind.returnChanged));
  }
  if (any(removed, _errors) ||
      any(added, _errors) ||
      any(removed, _throws) ||
      any(added, _throws)) {
    hints.add(const Hint(HintKind.errorHandlingChanged));
  }
  Set<String> literals(List<String> lines) => {
    for (final l in lines)
      for (final m in _literal.allMatches(l)) m[0]!,
  };
  final oldValues = literals(removed);
  final newValues = literals(added);
  if (removed.isNotEmpty &&
      added.isNotEmpty &&
      (oldValues.difference(newValues).isNotEmpty ||
          newValues.difference(oldValues).isNotEmpty)) {
    hints.add(const Hint(HintKind.valueChanged));
  }
  Set<String> calls(List<String> lines) => {
    for (final l in lines)
      for (final m in _call.allMatches(l))
        if (!_keywords.contains(m[1])) m[1]!,
  };
  final newCalls = calls(added).difference(calls(removed));
  if (newCalls.isNotEmpty) {
    hints.add(Hint(HintKind.callsChanged, names: newCalls.take(3).toList()));
  }
  return hints;
}

/// Cards for parts of a file that changed between two stored versions.
/// Very large or comment-only changes are skipped.
List<CardDraft> changeDrafts({
  required int repoId,
  required String path,
  required Language language,
  required List<String> before,
  required List<String> after,
  int maxCards = 3,
}) {
  final diff = diffLines(before, after);
  if (diff.approximate || !diff.hasChanges) return const [];
  final drafts = <CardDraft>[];
  for (final hunk in diff.hunks(context: 2)) {
    final removed = [for (final l in hunk.removed) l.text];
    final added = [for (final l in hunk.added) l.text];
    if (!_meaningfulChange([...removed, ...added])) continue;
    final range = hunk.newRange;
    if (range == null || range.$2 - range.$1 + 1 > 30) continue;
    if (removed.length > 30) continue;
    final oldSide = [
      for (final l in hunk.lines)
        if (l.type != DiffType.added) l,
    ];
    final hash = fnv64(
      'change|${normalizeFragment(removed)}|${normalizeFragment(added)}',
    );
    drafts.add(
      CardDraft(
        cardId: fnv64('$repoId|$path|$hash'),
        kind: CardKind.change,
        path: path,
        startLine: range.$1,
        endLine: range.$2,
        fragmentHash: hash,
        payload: CardPayload(
          label: path,
          fragmentKind: FragmentKind.block,
          recognition: Recognition.text,
          languageId: language.id,
          hints: changeHints(removed, added),
          before: [for (final l in oldSide) l.text],
          beforeStart: oldSide.isEmpty ? null : oldSide.first.oldLine,
          changedOld: [for (final l in hunk.removed) l.oldLine!],
          changedNew: [for (final l in hunk.added) l.newLine!],
        ),
      ),
    );
    if (drafts.length >= maxCards) break;
  }
  return drafts;
}
