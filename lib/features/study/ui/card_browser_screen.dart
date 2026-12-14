import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database.dart';
import '../../../core/layout/readable_width.dart';
import '../../../core/providers.dart';
import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/card_filter.dart';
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

/// Cards of a project grouped by file, with search and filters.
class CardBrowserScreen extends ConsumerStatefulWidget {
  const CardBrowserScreen({super.key, required this.repoId});

  final int repoId;

  @override
  ConsumerState<CardBrowserScreen> createState() => _CardBrowserScreenState();
}

class _CardBrowserScreenState extends ConsumerState<CardBrowserScreen> {
  final _search = TextEditingController();
  var _filter = const CardFilter();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    _search.clear();
    setState(() => _filter = const CardFilter());
  }

  String _statusLabel(Strings t, CardStatusFilter s) => switch (s) {
    CardStatusFilter.all => t.filterAll,
    CardStatusFilter.due => t.filterDue,
    CardStatusFilter.fresh => t.filterNew,
    CardStatusFilter.learned => t.filterLearned,
    CardStatusFilter.flagged => t.filterFlagged,
  };

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider).now().toUtc();
    final all = ref.watch(browsableCardsProvider(widget.repoId)).value;
    final cards = all ?? const <StudyCard>[];
    final kinds = {for (final c in cards) CardKind.values.byName(c.kind)};
    final shown = filterCards(
      cards,
      _filter,
      now: now,
      kindLabel: (k) => cardKindLabel(t, k),
    );
    final ids = shown.map((c) => c.cardId).toList();
    String? lastPath;

    return Scaffold(
      appBar: AppBar(title: Text(t.allCards)),
      body: ReadableWidth(
        maxWidth: ReadableWidth.list,
        child: all == null
            ? const Center(child: CircularProgressIndicator())
            : cards.isEmpty
            ? Center(child: Text(t.noCardsYet))
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: TextField(
                        key: const ValueKey('card-search'),
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: t.searchCards,
                          hintText: t.searchCardsHint,
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _filter.query.isEmpty
                              ? null
                              : IconButton(
                                  key: const ValueKey('clear-search'),
                                  tooltip: t.clearSearch,
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _search.clear();
                                    setState(
                                      () =>
                                          _filter = _filter.copyWith(query: ''),
                                    );
                                  },
                                ),
                        ),
                        onChanged: (v) => setState(
                          () => _filter = _filter.copyWith(query: v),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final s in CardStatusFilter.values)
                            ChoiceChip(
                              key: ValueKey('filter-${s.name}'),
                              label: Text(
                                '${_statusLabel(t, s)} '
                                '${cards.where((c) => matchesStatus(c, s, now)).length}',
                              ),
                              selected: _filter.status == s,
                              onSelected: (_) => setState(
                                () => _filter = _filter.copyWith(status: s),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (kinds.length > 1)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final k in CardKind.values)
                              if (kinds.contains(k))
                                FilterChip(
                                  key: ValueKey('kind-${k.name}'),
                                  avatar: Icon(cardKindIcon(k), size: 18),
                                  label: Text(cardKindLabel(t, k)),
                                  selected: _filter.kind == k,
                                  onSelected: (on) => setState(
                                    () => _filter = on
                                        ? _filter.copyWith(kind: k)
                                        : _filter.copyWith(clearKind: true),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          t.cardsShown(shown.length),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Text(
                              _filter.status == CardStatusFilter.flagged &&
                                      _filter.query.isEmpty
                                  ? t.noFlaggedCards
                                  : t.noCardsMatch,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              key: const ValueKey('clear-filters'),
                              onPressed: _clear,
                              child: Text(t.clearFilters),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverList.list(
                    children: [
                      for (final (i, c) in shown.indexed) ...[
                        if (c.path != lastPath)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Semantics(
                              header: true,
                              child: Text(
                                lastPath = c.path,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ),
                        _CardTile(
                          card: c,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  CardPreviewScreen(ids: ids, index: i),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
      ),
    );
  }
}

class _CardTile extends ConsumerWidget {
  const _CardTile({required this.card, required this.onTap});

  final StudyCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final kind = CardKind.values.byName(card.kind);
    final flagged = card.status == 'flagged';
    return ListTile(
      leading: Icon(flagged ? Icons.outlined_flag : cardKindIcon(kind)),
      title: Text(
        flagged
            ? '${cardKindLabel(t, kind)} • ${t.filterFlagged}'
            : cardKindLabel(t, kind),
      ),
      subtitle: Text(
        '${t.lineRange(card.startLine, card.endLine)} • ${CardPayload.fromJson(card.payload).label}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: flagged
          ? IconButton(
              key: ValueKey('restore-${card.cardId}'),
              tooltip: t.restoreCard,
              icon: const Icon(Icons.restore),
              onPressed: () async {
                // The tile leaves the filtered list, so keep the messenger.
                final messenger = ScaffoldMessenger.of(context);
                await ref.read(cardRepositoryProvider).restore(card.cardId);
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(t.cardRestored)));
              },
            )
          : null,
      onTap: onTap,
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

  Future<void> _setFlag(String cardId, bool flagged) async {
    final t = Strings.of(context)!;
    final cards = ref.read(cardRepositoryProvider);
    if (flagged) {
      await cards.setStatus(cardId, 'flagged');
    } else {
      await cards.restore(cardId);
    }
    ref.invalidate(loadedCardProvider(cardId));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(flagged ? t.cardFlagged : t.cardRestored)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final loaded = ref.watch(loadedCardProvider(widget.ids[_index]));
    return Scaffold(
      appBar: AppBar(
        title: Text('${_index + 1} / ${widget.ids.length}'),
        actions: [
          if (loaded case AsyncData(:final value?))
            value.card.status == 'flagged'
                ? IconButton(
                    key: const ValueKey('restore-card'),
                    tooltip: t.restoreCard,
                    icon: const Icon(Icons.restore),
                    onPressed: () => _setFlag(value.card.cardId, false),
                  )
                : IconButton(
                    key: const ValueKey('flag-card'),
                    tooltip: t.flagCard,
                    icon: const Icon(Icons.outlined_flag),
                    onPressed: () => _setFlag(value.card.cardId, true),
                  ),
        ],
      ),
      body: ReadableWidth(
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
        child: ReadableWidth(
          safeArea: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: TextButton.icon(
                  key: const ValueKey('previous-card'),
                  onPressed: _index > 0 ? () => _go(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                  label: Text(t.previous, overflow: TextOverflow.ellipsis),
                ),
              ),
              Flexible(
                child: TextButton.icon(
                  key: const ValueKey('next-card'),
                  onPressed: _index < widget.ids.length - 1
                      ? () => _go(1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                  label: Text(t.next, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
