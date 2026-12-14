import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/readable_width.dart';
import '../../../core/opening.dart';
import '../../../core/providers.dart';
import '../../../l10n/strings.dart';
import '../../settings/settings.dart';
import '../application/providers.dart';
import '../data/session_repository.dart';
import '../domain/scheduler.dart';
import 'card_view.dart';
import '../../interview/application/answer_recorder.dart';
import '../../interview/application/providers.dart';
import '../../interview/ui/recorder_panel.dart';

/// Starts a session and opens it, or explains why there is nothing to do.
/// An unfinished session is not given up without asking: it can be
/// continued instead. With [replace] the session takes the place of the
/// current screen, the summary of the previous one.
Future<void> startSession(
  BuildContext context,
  WidgetRef ref, {
  int? repoId,
  bool interview = false,
  bool replace = false,
}) {
  final t = Strings.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final sessions = ref.read(sessionRepositoryProvider);
  final size = ref.read(settingsProvider).sessionSize;
  return ref.read(openingProvider.notifier).run(() async {
    final unfinished = await sessions.active();
    if (unfinished != null && !unfinished.finished) {
      if (!context.mounted) return;
      final startNew = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.unfinishedSessionTitle),
          content: Text(
            t.unfinishedSessionBody(
              unfinished.index + 1,
              unfinished.queue.length,
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('continue-unfinished'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.continueUnfinished),
            ),
            FilledButton(
              key: const ValueKey('start-new-session'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t.startNewSession),
            ),
          ],
        ),
      );
      if (startNew == null) return;
      if (!startNew) {
        _openSession(navigator, unfinished.id, replace: replace);
        return;
      }
    }
    final id = await sessions.start(
      repoId: repoId,
      size: size,
      mode: interview ? 'interview' : 'study',
      kinds: interview ? interviewKinds : null,
    );
    if (id == null) {
      messenger.showSnackBar(SnackBar(content: Text(t.noCardsToStudy)));
      if (replace) navigator.pop();
      return;
    }
    _openSession(navigator, id, replace: replace);
  });
}

/// Opens the unfinished session [id] again.
Future<void> resumeSession(BuildContext context, WidgetRef ref, String id) {
  final navigator = Navigator.of(context);
  return ref
      .read(openingProvider.notifier)
      .run(() async => _openSession(navigator, id));
}

void _openSession(NavigatorState navigator, String id, {bool replace = false}) {
  final route = MaterialPageRoute<void>(
    builder: (_) => SessionScreen(sessionId: id),
  );
  unawaited(replace ? navigator.pushReplacement(route) : navigator.push(route));
}

/// Asks before an unfinished session is ended.
Future<bool> confirmEndSession(BuildContext context) async {
  final t = Strings.of(context)!;
  final end = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.endSessionTitle),
      content: Text(t.endSessionBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const ValueKey('confirm-end-session'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(t.endSession),
        ),
      ],
    ),
  );
  return end ?? false;
}

/// One study session: question, reveal, self-assessment, next card and a
/// summary at the end. Progress is stored after every step, so the session
/// can be resumed after closing the app.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  /// The card shown last, kept on screen while an ended session closes.
  Widget? _step;
  var _closing = false;

  /// A session that was ended early has nothing to sum up, so its screen
  /// closes instead of showing an empty summary. A screen under another one
  /// closes when it comes to the top.
  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        Navigator.of(context).pop();
      } else {
        _closing = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    // Builds again when the screen comes to the top.
    ModalRoute.of(context);
    final session = ref.watch(sessionProvider(widget.sessionId));
    switch (session) {
      case AsyncData(value: final s?) when !s.finished:
        return _step = _SessionStep(
          key: ValueKey('${s.id}-${s.index}'),
          session: s,
        );
      case AsyncData(value: final s?) when s.row.status == 'abandoned':
        _close();
        return _step ?? const Scaffold();
      case AsyncData(value: final s?):
        return _SummaryView(session: s);
      case AsyncData() || AsyncError():
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(t.cardUnavailable)),
        );
      default:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
  }
}

class _SessionStep extends ConsumerStatefulWidget {
  const _SessionStep({super.key, required this.session});

  final StudySession session;

  @override
  ConsumerState<_SessionStep> createState() => _SessionStepState();
}

class _SessionStepState extends ConsumerState<_SessionStep> {
  bool _revealed = false;
  bool _busy = false;
  int? _choice;

  StudySession get _session => widget.session;

  AnswerSlot get _slot => (
    cardId: _session.currentCardId!,
    sessionId: _session.id,
    position: _session.index,
  );

  /// Turns the microphone off before the card is left, so the answer is
  /// stored with this card. See [AnswerRecorder.leave].
  Future<void> _leaveCard() async {
    if (!_session.isInterview) return;
    await ref.read(answerRecorderProvider(_slot).notifier).leave();
  }

  Future<void> _answer(Outcome outcome) async {
    if (_busy) return;
    setState(() => _busy = true);
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final sessions = ref.read(sessionRepositoryProvider);
    final sessionId = _session.id;
    final position = _session.index;
    var stored = false;
    try {
      await _leaveCard();
      if (!mounted) return;
      stored = await sessions.answer(sessionId, position, outcome);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t.errorUnexpected)));
    } finally {
      // On success the session stream rebuilds this step with a new key.
      if (!stored && mounted) setState(() => _busy = false);
    }
    if (stored && outcome == Outcome.flag) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(t.cardFlagged),
            action: SnackBarAction(
              label: t.undo,
              onPressed: () => sessions.undoFlag(sessionId, position),
            ),
          ),
        );
    }
  }

  Future<void> _editNote(String cardId) async {
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(sessionRepositoryProvider);
    final existing = await repo.note(cardId);
    if (!mounted) return;
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: existing?.body ?? ''),
    );
    if (body == null || body.trim() == (existing?.body ?? '')) return;
    await repo.saveNote(cardId, body, sessionId: _session.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(body.trim().isEmpty ? t.noteDeleted : t.noteSaved),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final cardId = _session.currentCardId!;
    final loaded = ref.watch(sessionCardProvider(_slot));
    final hasNote = ref.watch(cardNoteProvider(cardId)).value != null;
    final total = _session.queue.length;
    // The recording lasts as long as the card is shown, also while the
    // panel is scrolled out of the list and rebuilt later.
    if (_session.isInterview) ref.watch(answerRecorderProvider(_slot).notifier);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(_leaveCard());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _session.isInterview
                ? t.interviewCardOf(_session.index + 1, total)
                : t.cardOf(_session.index + 1, total),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(value: _session.index / total),
          ),
          actions: [
            IconButton(
              key: const ValueKey('note'),
              tooltip: hasNote ? t.editNote : t.addNote,
              icon: Icon(hasNote ? Icons.sticky_note_2 : Icons.edit_note),
              onPressed: () => _editNote(cardId),
            ),
            PopupMenuButton<String>(
              key: const ValueKey('session-menu'),
              onSelected: (value) => switch (value) {
                'flag' => _answer(Outcome.flag),
                _ => _end(context),
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  key: const ValueKey('flag'),
                  value: 'flag',
                  child: Text(t.flagCard),
                ),
                PopupMenuItem(
                  key: const ValueKey('end-session'),
                  value: 'end',
                  child: Text(t.endSession),
                ),
              ],
            ),
          ],
        ),
        body: ReadableWidth(
          child: switch (loaded) {
            AsyncData(value: final card?) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CardView(
                  card: card,
                  revealed: _revealed,
                  choice: _choice,
                  onChoice: (c) => setState(() => _choice = c),
                ),
                if (_session.isInterview) ...[
                  const SizedBox(height: 16),
                  RecorderPanel(slot: _slot),
                ],
              ],
            ),
            AsyncData() || AsyncError() => Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(t.cardUnavailable)),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
        // Outside the scrolling card, so revealing and grading stay in reach
        // on short windows such as a phone in landscape.
        bottomNavigationBar: ReadableWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: _revealed
                ? _GradeBar(
                    step: loaded.value?.card.step ?? 0,
                    enabled: !_busy,
                    onGrade: _answer,
                  )
                : Row(
                    children: [
                      TextButton(
                        key: const ValueKey('skip'),
                        onPressed: _busy ? null : () => _answer(Outcome.skip),
                        child: Text(t.skip),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('reveal'),
                          onPressed: loaded.value == null
                              ? null
                              : () => setState(() => _revealed = true),
                          child: Text(t.showSource),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _end(BuildContext context) async {
    final navigator = Navigator.of(context);
    final sessions = ref.read(sessionRepositoryProvider);
    if (!await confirmEndSession(context) || !mounted) return;
    await _leaveCard();
    await sessions.abandon(_session.id);
    navigator.pop();
  }
}

class _GradeBar extends ConsumerWidget {
  const _GradeBar({
    required this.step,
    required this.enabled,
    required this.onGrade,
  });

  final int step;
  final bool enabled;
  final ValueChanged<Outcome> onGrade;

  /// Space around the text of a button, and between buttons.
  static const _padding = 4.0;
  static const _gap = 3.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider).now();
    String hint(Grade grade) {
      final next = schedule(grade, step, now);
      if (grade == Grade.again) return t.inMinutes(againDelay.inMinutes);
      final days = calendarDaysBetween(now, next.dueUtc);
      return days == 1 ? t.tomorrow : t.inDays(days);
    }

    final grades = [
      (Outcome.again, t.gradeAgain),
      (Outcome.hard, t.gradeHard),
      (Outcome.good, t.gradeGood),
      (Outcome.easy, t.gradeEasy),
    ];
    final labelStyle = theme.textTheme.labelLarge;
    // Only the size of the small style: the colour comes from the button,
    // so the hint is as readable as the label on a filled button.
    final small = theme.textTheme.labelSmall;
    final hintStyle = TextStyle(
      fontSize: small?.fontSize,
      fontWeight: small?.fontWeight,
      letterSpacing: small?.letterSpacing,
      height: small?.height,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        double widthOf(String text, TextStyle? style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        var widest = 0.0;
        for (final (outcome, label) in grades) {
          for (final w in [
            widthOf(label, labelStyle),
            widthOf(hint(outcome.grade!), hintStyle),
          ]) {
            if (w > widest) widest = w;
          }
        }
        // Four in a row while every label and hint fits on one line, for
        // example with large text on a narrow phone; two rows of two
        // otherwise, where the text may wrap.
        final inRow =
            widest + 2 * (_padding + _gap) + 2 <= constraints.maxWidth / 4;

        Widget button(Outcome outcome, String label) {
          final child = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: inRow ? 1 : null,
              ),
              Text(
                hint(outcome.grade!),
                textAlign: TextAlign.center,
                style: hintStyle,
                maxLines: inRow ? 1 : null,
              ),
            ],
          );
          final onPressed = enabled ? () => onGrade(outcome) : null;
          const style = ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: _padding, vertical: 10),
            ),
            minimumSize: WidgetStatePropertyAll(Size(48, 56)),
          );
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _gap,
                vertical: 2,
              ),
              child: outcome == Outcome.good
                  ? FilledButton(
                      key: ValueKey('grade-${outcome.name}'),
                      style: style,
                      onPressed: onPressed,
                      child: child,
                    )
                  : OutlinedButton(
                      key: ValueKey('grade-${outcome.name}'),
                      style: style,
                      onPressed: onPressed,
                      child: child,
                    ),
            ),
          );
        }

        final buttons = [for (final (o, label) in grades) button(o, label)];
        if (inRow) return Row(children: buttons);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final pair in [buttons.sublist(0, 2), buttons.sublist(2)])
              // Both buttons of a row are as tall as the taller one.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: pair,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    return AlertDialog(
      title: Text(t.noteTitle),
      content: TextField(
        key: const ValueKey('note-field'),
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
        maxLength: 2000,
        decoration: InputDecoration(hintText: t.noteHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const ValueKey('save-note'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(t.save),
        ),
      ],
    );
  }
}

String formatDuration(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

class _SummaryView extends ConsumerWidget {
  const _SummaryView({required this.session});

  final StudySession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final summary = ref.watch(_summaryProvider(session.id));
    final opening = ref.watch(openingProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.sessionDone)),
      body: ReadableWidth(
        child: switch (summary) {
          AsyncData(:final value) => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                t.summaryAnswered(value.answered),
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                t.summaryTime(formatDuration(value.duration)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (outcome, label) in [
                    (Outcome.again, t.gradeAgain),
                    (Outcome.hard, t.gradeHard),
                    (Outcome.good, t.gradeGood),
                    (Outcome.easy, t.gradeEasy),
                  ])
                    Chip(label: Text('$label: ${value.counts[outcome] ?? 0}')),
                  if ((value.counts[Outcome.skip] ?? 0) > 0)
                    Chip(
                      label: Text(
                        t.summarySkipped(value.counts[Outcome.skip]!),
                      ),
                    ),
                  if ((value.counts[Outcome.flag] ?? 0) > 0)
                    Chip(
                      label: Text(
                        t.summaryFlagged(value.counts[Outcome.flag]!),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (value.dueLeft > 0)
                Text(t.reviewsDue(value.dueLeft), textAlign: TextAlign.center)
              else if (value.nextDueUtc != null)
                Text(
                  t.nextReviewAt(
                    _reviewDate(
                      value.nextDueUtc!.toLocal(),
                      Localizations.localeOf(context).toLanguageTag(),
                    ),
                  ),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('finish'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t.finish),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('another-session'),
                onPressed: opening
                    ? null
                    : () => startSession(
                        context,
                        ref,
                        repoId: session.row.repoId,
                        interview: session.isInterview,
                        replace: true,
                      ),
                child: Text(t.anotherSession),
              ),
            ],
          ),
          AsyncError() => Center(child: Text(t.errorUnexpected)),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

/// Reviews counted in days start at midnight, so their time is left out;
/// a card rated "again" comes back at a time of day.
String _reviewDate(DateTime local, String locale) {
  final date = DateFormat.yMMMd(locale);
  if (local.hour == 0 && local.minute == 0) return date.format(local);
  return date.add_Hm().format(local);
}

final _summaryProvider = FutureProvider.autoDispose
    .family<SessionSummary, String>(
      (ref, id) => ref.watch(sessionRepositoryProvider).summary(id),
    );
