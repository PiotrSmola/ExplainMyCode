import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/cards.dart';
import 'card_view.dart';

IconData cardKindIcon(CardKind kind) => switch (kind) {
  CardKind.recall => Icons.short_text,
  CardKind.condition => Icons.call_split,
  CardKind.explain => Icons.psychology_outlined,
  CardKind.locate => Icons.travel_explore,
  CardKind.section => Icons.article_outlined,
  CardKind.change => Icons.difference_outlined,
};

String cardKindLabel(Strings t, CardKind kind) => switch (kind) {
  CardKind.recall => t.kindRecall,
  CardKind.condition => t.kindCondition,
  CardKind.explain => t.kindExplain,
  CardKind.locate => t.kindLocate,
  CardKind.section => t.kindSection,
  CardKind.change => t.kindChange,
};

/// All active cards of a project, grouped by file.
class CardBrowserScreen extends ConsumerWidget {
  const CardBrowserScreen({super.key, required this.repoId});

  final int repoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final cards = ref.watch(projectCardsProvider(repoId)).value ?? const [];
    final ids = cards.map((c) => c.cardId).toList();
    String? lastPath;
    return Scaffold(
      appBar: AppBar(title: Text(t.allCards)),
      body: SafeArea(
        child: cards.isEmpty
            ? Center(child: Text(t.noCardsYet))
            : ListView(
                children: [
                  for (final (i, c) in cards.indexed) ...[
                    if (c.path != lastPath)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          lastPath = c.path,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ListTile(
                      leading: Icon(
                        cardKindIcon(CardKind.values.byName(c.kind)),
                      ),
                      title: Text(
                        cardKindLabel(t, CardKind.values.byName(c.kind)),
                      ),
                      subtitle: Text(
                        '${t.lineRange(c.startLine, c.endLine)} • ${CardPayload.fromJson(c.payload).label}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CardPreviewScreen(ids: ids, index: i),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Shows single cards without grading, for browsing.
class CardPreviewScreen extends ConsumerStatefulWidget {
  const CardPreviewScreen({super.key, required this.ids, required this.index});

  final List<String> ids;
  final int index;

  @override
  ConsumerState<CardPreviewScreen> createState() => _CardPreviewScreenState();
}

class _CardPreviewScreenState extends ConsumerState<CardPreviewScreen> {
  late int _index = widget.index;
  bool _revealed = false;
  int? _choice;

  void _go(int delta) => setState(() {
    _index += delta;
    _revealed = false;
    _choice = null;
  });

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final loaded = ref.watch(loadedCardProvider(widget.ids[_index]));
    return Scaffold(
      appBar: AppBar(title: Text('${_index + 1} / ${widget.ids.length}')),
      body: SafeArea(
        child: switch (loaded) {
          AsyncData(:final value?) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CardView(
                card: value,
                revealed: _revealed,
                choice: _choice,
                onChoice: (c) => setState(() => _choice = c),
              ),
              const SizedBox(height: 16),
              if (!_revealed)
                FilledButton(
                  key: const ValueKey('reveal'),
                  onPressed: () => setState(() => _revealed = true),
                  child: Text(t.showSource),
                ),
            ],
          ),
          AsyncData() => Center(child: Text(t.cardUnavailable)),
          AsyncError() => Center(child: Text(t.cardUnavailable)),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
      bottomNavigationBar: BottomAppBar(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: _index > 0 ? () => _go(-1) : null,
              icon: const Icon(Icons.chevron_left),
              label: Text(t.previous),
            ),
            TextButton.icon(
              onPressed: _index < widget.ids.length - 1 ? () => _go(1) : null,
              icon: const Icon(Icons.chevron_right),
              label: Text(t.next),
            ),
          ],
        ),
      ),
    );
  }
}
