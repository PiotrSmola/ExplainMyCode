import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/readable_width.dart';
import '../../../core/now.dart';
import '../../../core/opening.dart';
import '../../../l10n/strings.dart';
import '../../projects/application/providers.dart';
import '../../projects/ui/projects_screen.dart';
import '../../settings/settings.dart';
import '../../settings/settings_screen.dart';
import '../application/providers.dart';
import '../domain/session_planner.dart';
import 'session_screen.dart';
import '../../interview/application/providers.dart';

/// Today's reviews, an unfinished session and per-project study entry points.
class StudyTab extends ConsumerWidget {
  const StudyTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final now = ref.watch(nowProvider).toUtc();
    final candidates = ref.watch(candidatesProvider).value ?? const [];
    final projects = ref.watch(projectsProvider).value ?? const [];
    final active = ref.watch(activeSessionProvider).value;
    final size = ref.watch(settingsProvider.select((s) => s.sessionSize));
    final opening = ref.watch(openingProvider);
    final counts = countToday(candidates, now);
    final available = counts.due + counts.fresh;
    final interviewable = [
      for (final c in candidates)
        if (interviewKinds.contains(c.kind) &&
            (c.status == 'new' || c.isDue(now)))
          c,
    ].length;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.tabStudy),
        actions: const [SettingsButton()],
      ),
      body: ReadableWidth(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (active != null && !active.finished) ...[
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        t.sessionInProgress(
                          active.index + 1,
                          active.queue.length,
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      // Wraps instead of overflowing with large text.
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            key: const ValueKey('abandon-session'),
                            onPressed: () async {
                              final sessions = ref.read(
                                sessionRepositoryProvider,
                              );
                              if (await confirmEndSession(context)) {
                                await sessions.abandon(active.id);
                              }
                            },
                            child: Text(t.endSession),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('resume-session'),
                            icon: const Icon(Icons.play_arrow),
                            label: Text(t.resumeSession),
                            onPressed: opening
                                ? null
                                : () => resumeSession(context, ref, active.id),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(t.studyToday, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      '${t.reviewsDue(counts.due)} • '
                      '${t.newCards(counts.fresh)}',
                    ),
                    // With nothing to study, say why instead of offering a
                    // session of no cards.
                    if (available == 0) ...[
                      const SizedBox(height: 12),
                      Text(
                        key: const ValueKey('nothing-to-study'),
                        projects.isEmpty ? t.noProjectsYet : t.noCardsToStudy,
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('start-session'),
                        icon: const Icon(Icons.school_outlined),
                        label: Text(
                          t.startSession(available < size ? available : size),
                        ),
                        onPressed: opening
                            ? null
                            : () => startSession(context, ref),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('start-interview'),
                        icon: const Icon(Icons.record_voice_over_outlined),
                        // On a narrow screen the part in brackets moves to
                        // a second line as a whole.
                        label: Text(
                          t.startInterview,
                          textAlign: TextAlign.center,
                        ),
                        onPressed: interviewable == 0 || opening
                            ? null
                            : () => startSession(context, ref, interview: true),
                      ),
                    ],
                    if (projects.isEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('study-try-example'),
                        icon: const Icon(Icons.school_outlined),
                        label: Text(t.tryExample),
                        onPressed: opening
                            ? null
                            : () => openSampleProject(context, ref),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (projects.length > 1) ...[
              const SizedBox(height: 24),
              Text(t.yourProjects, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final p in projects)
                Builder(
                  builder: (context) {
                    final repoId = p.repository.repoId;
                    final own = countToday(
                      candidates.where((c) => c.repoId == repoId),
                      now,
                    );
                    return ListTile(
                      key: ValueKey('study-project-$repoId'),
                      contentPadding: EdgeInsets.zero,
                      title: Text('${p.repository.owner}/${p.repository.name}'),
                      subtitle: Text(
                        '${t.reviewsDue(own.due)} • '
                        '${t.newCards(own.fresh)}',
                      ),
                      trailing: IconButton(
                        tooltip: t.studyProject,
                        icon: const Icon(Icons.play_circle_outline),
                        onPressed: own.due + own.fresh == 0 || opening
                            ? null
                            : () => startSession(context, ref, repoId: repoId),
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}
