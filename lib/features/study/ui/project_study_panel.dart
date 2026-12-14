import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database.dart';
import '../../../core/opening.dart';
import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/cards.dart';
import 'card_browser_screen.dart';
import 'session_screen.dart';
import '../../../core/widgets/info_label.dart';

/// Card summary and study entry points on the project screen.
class ProjectStudyPanel extends ConsumerWidget {
  const ProjectStudyPanel({super.key, required this.repo});

  final Repository repo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final cards =
        ref.watch(projectCardsProvider(repo.repoId)).value ?? const [];
    final opening = ref.watch(openingProvider);
    final byKind = <CardKind, int>{};
    for (final c in cards) {
      final kind = CardKind.values.byName(c.kind);
      byKind[kind] = (byKind[kind] ?? 0) + 1;
    }
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.cardCount(cards.length), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final MapEntry(:key, :value) in byKind.entries)
                  InfoLabel(
                    icon: cardKindIcon(key),
                    text: t.kindCount(cardKindLabel(t, key), value),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey('study-project'),
              icon: const Icon(Icons.school_outlined),
              label: Text(t.studyProject),
              onPressed: cards.isEmpty || opening
                  ? null
                  : () => startSession(context, ref, repoId: repo.repoId),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('browse-cards'),
              icon: const Icon(Icons.style_outlined),
              label: Text(t.browseCards),
              onPressed: cards.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CardBrowserScreen(repoId: repo.repoId),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
