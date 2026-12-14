import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform.dart';
import '../../../l10n/strings.dart';
import '../../projects/domain/repo_ref.dart';
import '../../settings/settings.dart';
import '../../source/domain/language.dart';
import '../../source/ui/code_view.dart';
import '../data/card_repository.dart';
import '../domain/cards.dart';
import '../domain/fragments.dart';
import '../../source/ui/language_label.dart';

/// Placeholder for hidden text. Its length does not depend on the answer.
const hiddenMark = '▒▒▒▒▒▒▒▒';

final platformProvider = Provider<PlatformBridge>(
  (ref) => const PlatformBridge(),
);

/// Text size multiplier for code, adjustable in settings.
final codeScaleProvider = Provider<double>(
  (ref) => ref.watch(settingsProvider.select((s) => s.codeScale)),
);

/// Whether long code lines wrap, adjustable in settings.
final codeWrapProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s.codeWrap)),
);

/// Shows one card. Before [revealed] the hidden text is not part of the
/// widget tree at all, so it cannot leak through selection, the clipboard or
/// the accessibility tree.
class CardView extends ConsumerWidget {
  const CardView({
    super.key,
    required this.card,
    required this.revealed,
    this.choice,
    this.onChoice,
    this.graded = true,
  });

  final LoadedCard card;
  final bool revealed;

  /// Whether the learner grades the card afterwards, as in a session. The
  /// card preview has no grades.
  final bool graded;

  /// Selected option of a locate card.
  final int? choice;
  final ValueChanged<int>? onChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final p = card.payload;
    final c = card.card;
    final language = languageById(p.languageId);
    final scale = ref.watch(codeScaleProvider);
    final wrap = ref.watch(codeWrapProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          c.path,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            // Before the reveal a locate card names only the line in
            // question: the range of its part is the answer.
            if (card.kind == CardKind.locate &&
                !revealed &&
                p.probeLine != null)
              t.lineNumber(p.probeLine!)
            else
              t.lineRange(c.startLine, c.endLine),
            languageLabel(t, language),
            _recognitionLabel(t, p.recognition),
          ].join(' • '),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text(
          _question(t, card.kind, p, language),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        ..._body(context, t, scale, wrap),
        if (revealed) ...[
          const SizedBox(height: 12),
          _RevealFooter(
            key: ValueKey(card.card.cardId),
            card: card,
            graded: graded,
          ),
        ],
      ],
    );
  }

  List<Widget> _body(BuildContext context, Strings t, double scale, bool wrap) {
    final p = card.payload;
    final c = card.card;
    final fragment = card.fragment;
    final theme = Theme.of(context);

    List<CodeLine> fullLines({Set<int> highlight = const {}}) => [
      for (var i = 0; i < fragment.length; i++)
        CodeLine(
          c.startLine + i,
          fragment[i],
          highlight: highlight.contains(c.startLine + i),
        ),
    ];

    switch (card.kind) {
      case CardKind.recall:
      case CardKind.condition:
        final masked = p.masked.toSet();
        if (revealed) {
          return [
            CodeView(
              lines: fullLines(highlight: masked),
              scale: scale,
              wrap: wrap,
            ),
          ];
        }
        return [
          CodeView(
            scale: scale,
            wrap: wrap,
            lines: [
              for (var i = 0; i < fragment.length; i++)
                if (masked.contains(c.startLine + i))
                  _maskedLine(c.startLine + i, fragment[i], p, t)
                else
                  CodeLine(c.startLine + i, fragment[i]),
            ],
          ),
        ];
      case CardKind.explain:
      case CardKind.section:
        final visible = p.visibleLines.clamp(1, fragment.length);
        if (revealed) {
          return [CodeView(lines: fullLines(), scale: scale, wrap: wrap)];
        }
        return [
          CodeView(
            scale: scale,
            wrap: wrap,
            lines: [
              for (var i = 0; i < visible; i++)
                CodeLine(c.startLine + i, fragment[i]),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t.hiddenLines(fragment.length - visible),
            style: theme.textTheme.bodySmall,
          ),
        ];
      case CardKind.locate:
        final probe = p.probeLine!;
        return [
          CodeView(
            scale: scale,
            wrap: wrap,
            lines: [CodeLine(probe, card.lines[probe - 1].trim())],
          ),
          const SizedBox(height: 12),
          RadioGroup<int>(
            groupValue: choice,
            onChanged: (value) {
              if (!revealed && value != null) onChoice?.call(value);
            },
            child: Column(
              children: [
                for (var i = 0; i < p.choices.length; i++)
                  RadioListTile<int>(
                    key: ValueKey('choice-$i'),
                    value: i,
                    enabled: !revealed,
                    contentPadding: EdgeInsets.zero,
                    // Parts of code are named in code, sections in prose.
                    title: Text(
                      p.choices[i],
                      style:
                          languageById(p.languageId).category ==
                              FileCategory.code
                          ? theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                            )
                          : theme.textTheme.bodyMedium,
                    ),
                    secondary: !revealed
                        ? null
                        : i == p.answer
                        ? Icon(
                            Icons.check_circle,
                            color: theme.colorScheme.primary,
                            semanticLabel: t.correctAnswer,
                          )
                        : i == choice
                        ? Icon(
                            Icons.cancel,
                            color: theme.colorScheme.error,
                            semanticLabel: t.wrongAnswer,
                          )
                        : null,
                  ),
              ],
            ),
          ),
          if (revealed) ...[
            const SizedBox(height: 8),
            CodeView(
              lines: fullLines(highlight: {probe}),
              scale: scale,
              wrap: wrap,
            ),
          ],
        ];
      case CardKind.change:
        final start = p.beforeStart ?? 1;
        final removed = p.changedOld.toSet();
        return [
          Text(t.versionBefore, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          CodeView(
            scale: scale,
            wrap: wrap,
            lines: [
              for (var i = 0; i < p.before.length; i++)
                CodeLine(
                  start + i,
                  p.before[i],
                  highlight: removed.contains(start + i),
                  semanticLabel: removed.contains(start + i)
                      ? '${t.lineRemoved}: ${p.before[i]}'
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(t.versionAfter, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          CodeView(
            scale: scale,
            wrap: wrap,
            lines: [
              for (var i = 0; i < fragment.length; i++)
                CodeLine(
                  c.startLine + i,
                  fragment[i],
                  highlight: p.changedNew.contains(c.startLine + i),
                  semanticLabel: p.changedNew.contains(c.startLine + i)
                      ? '${t.lineAdded}: ${fragment[i]}'
                      : null,
                ),
            ],
          ),
        ];
    }
  }

  CodeLine _maskedLine(int number, String line, CardPayload p, Strings t) {
    if (card.kind == CardKind.condition &&
        p.maskStart != null &&
        p.maskEnd != null &&
        p.maskEnd! <= line.length) {
      final before = line.substring(0, p.maskStart!);
      final after = line.substring(p.maskEnd!);
      final open = line.substring(p.maskStart!).startsWith('(') ? '(' : '';
      final close = open.isEmpty ? '' : ')';
      return CodeLine(
        number,
        '$before$open$hiddenMark$close$after',
        semanticLabel: '$before ${t.hiddenCondition} $after',
      );
    }
    final indent = line.substring(0, line.length - line.trimLeft().length);
    return CodeLine(number, '$indent$hiddenMark', semanticLabel: t.hiddenLine);
  }
}

class _RevealFooter extends ConsumerStatefulWidget {
  const _RevealFooter({super.key, required this.card, required this.graded});

  final LoadedCard card;
  final bool graded;

  @override
  ConsumerState<_RevealFooter> createState() => _RevealFooterState();
}

class _RevealFooterState extends ConsumerState<_RevealFooter> {
  /// Self-check points the learner ticked off. They help while comparing
  /// and are not stored.
  final _ticked = <int>{};

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final p = card.payload;
    final c = card.card;
    final repo = card.repository;
    final hints = p.hints;
    final url = RepoRef(
      repo.owner,
      repo.name,
    ).blobUrl(c.commitSha, c.path, startLine: c.startLine, endLine: c.endLine);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((card.kind == CardKind.explain || card.kind == CardKind.change) &&
            hints.isNotEmpty) ...[
          Text(t.selfCheck, style: theme.textTheme.titleSmall),
          for (final (i, h) in hints.indexed)
            CheckboxListTile(
              key: ValueKey('hint-$i'),
              value: _ticked.contains(i),
              onChanged: (on) => setState(
                () => on == true ? _ticked.add(i) : _ticked.remove(i),
              ),
              title: Text(_hintText(t, h)),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
          const SizedBox(height: 8),
        ],
        if (card.kind == CardKind.explain || card.kind == CardKind.section)
          Text(
            widget.graded ? t.compareYourAnswer : t.compareYourExplanation,
            style: theme.textTheme.bodySmall,
          ),
        if (card.kind == CardKind.change)
          Text(t.proposeTest, style: theme.textTheme.bodySmall),
        if (!repo.builtIn)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('open-github'),
              icon: const Icon(Icons.open_in_new),
              label: Text(t.openOnGitHub),
              onPressed: () async {
                final ok = await ref.read(platformProvider).openGitHub(url);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(t.cannotOpenLink)));
                }
              },
            ),
          ),
      ],
    );
  }
}

String _question(Strings t, CardKind kind, CardPayload p, Language language) =>
    switch (kind) {
      CardKind.recall =>
        language.category == FileCategory.config ? t.qRecallConfig : t.qRecall,
      CardKind.condition => t.qCondition,
      CardKind.explain => switch (language.category) {
        FileCategory.code when p.fragmentKind != FragmentKind.paragraph =>
          t.qExplainCode,
        FileCategory.config => t.qExplainConfig,
        _ => t.qExplainText,
      },
      CardKind.section => t.qSection(p.label),
      CardKind.locate => t.qLocate,
      CardKind.change => t.qChange,
    };

String _recognitionLabel(Strings t, Recognition r) => switch (r) {
  Recognition.text => t.recognitionText,
  Recognition.heuristic => t.recognitionHeuristic,
  Recognition.parser => t.recognitionParser,
  Recognition.manual => t.recognitionManual,
};

String _hintText(Strings t, Hint h) => switch (h.kind) {
  HintKind.returns => t.hintReturns(h.count),
  HintKind.branches => t.hintBranches,
  HintKind.loops => t.hintLoops,
  HintKind.errors => t.hintErrors,
  HintKind.throws => t.hintThrows,
  HintKind.async => t.hintAsync,
  HintKind.calls => t.hintCalls(h.names.length, h.names.join(', ')),
  HintKind.state => t.hintState,
  HintKind.conditionChanged => t.hintConditionChanged,
  HintKind.valueChanged => t.hintValueChanged,
  HintKind.errorHandlingChanged => t.hintErrorHandlingChanged,
  HintKind.returnChanged => t.hintReturnChanged,
  HintKind.callsChanged => t.hintCallsChanged(
    h.names.length,
    h.names.join(', '),
  ),
  HintKind.removedOnly => t.hintRemovedOnly,
  HintKind.addedOnly => t.hintAddedOnly,
};
