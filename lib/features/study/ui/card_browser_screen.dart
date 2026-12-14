import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database.dart';
import '../../../core/layout/list_detail_layout.dart';
import '../../../core/layout/readable_width.dart';
import '../../../core/now.dart';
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

/// Cards of a project grouped by file, with search and filters. Windows with
/// room for two panes preview the chosen card beside the list; narrower ones
/// open the preview on its own screen.
class CardBrowserScreen extends ConsumerStatefulWidget {
  const CardBrowserScreen({super.key, required this.repoId});

  final int repoId;

  @override
  ConsumerState<CardBrowserScreen> createState() => _CardBrowserScreenState();
}

class _CardBrowserScreenState extends ConsumerState<CardBrowserScreen> {
  final _search = TextEditingController();
  var _filter = const CardFilter();

  /// The preview beside the list: the cards that were listed when one was
  /// chosen, as a preview on its own screen gets them, and its position.
  ({List<String> ids, int index})? _preview;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(List<String> ids, int index) {
    if (ListDetailLayout.splits(context)) {
      setState(() => _preview = (ids: ids, index: index));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CardPreviewScreen(ids: ids, index: index),
      ),
    );
  }

  Future<void> _restore(String cardId) async {
    final t = Strings.of(context)!;
    // The tile leaves the filtered list, so keep the messenger.
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(cardRepositoryProvider).restore(cardId);
    // The preview beside the list shows the card's state too.
    if (mounted) ref.invalidate(loadedCardProvider(cardId));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.cardRestored)));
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
    final now = ref.watch(nowProvider).toUtc();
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
    final split = cards.isNotEmpty && ListDetailLayout.splits(context);
    final preview = _preview;
    final previewed = preview == null || !split
        ? null
        : preview.ids[preview.index];
    String? lastPath;

    final list = Scaffold(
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
                          selected: c.cardId == previewed,
                          onTap: () => _open(ids, i),
                          onRestore: () => _restore(c.cardId),
                        ),
                      ],
                    ],
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
      ),
    );
    return ListDetailLayout(
      list: list,
      detail: !split
          ? null
          : preview == null
          ? DetailPlaceholder(
              icon: Icons.style_outlined,
              message: t.selectCardHint,
            )
          : CardPreviewScreen(
              key: ValueKey(previewed),
              ids: preview.ids,
              index: preview.index,
              onIndexChanged: (i) =>
                  setState(() => _preview = (ids: preview.ids, index: i)),
            ),
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.card,
    required this.selected,
    required this.onTap,
    required this.onRestore,
  });

  final StudyCard card;

  /// Whether the preview beside the list shows this card.
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final kind = CardKind.values.byName(card.kind);
    final flagged = card.status == 'flagged';
    final payload = CardPayload.fromJson(card.payload);
    return ListTile(
      key: ValueKey('card-tile-${card.cardId}'),
      selected: selected,
      selectedColor: scheme.onSecondaryContainer,
      selectedTileColor: scheme.secondaryContainer,
      leading: Icon(flagged ? Icons.outlined_flag : cardKindIcon(kind)),
      title: Text(
        flagged
            ? '${cardKindLabel(t, kind)} • ${t.filterFlagged}'
            : cardKindLabel(t, kind),
      ),
      subtitle: Text(
        // The part a locate card asks about is its answer: the list names
        // only the line in question, as the card does.
        kind == CardKind.locate && payload.probeLine != null
            ? t.lineNumber(payload.probeLine!)
            : '${t.lineRange(card.startLine, card.endLine)} • ${payload.label}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: flagged
          ? IconButton(
              key: ValueKey('restore-${card.cardId}'),
              tooltip: t.restoreCard,
              icon: const Icon(Icons.restore),
              onPressed: onRestore,
            )
          : null,
      onTap: onTap,
    );
  }
}

/// Shows single cards without grading, for browsing.
class CardPreviewScreen extends ConsumerStatefulWidget {
  const CardPreviewScreen({
    super.key,
    required this.ids,
    required this.index,
    this.onIndexChanged,
  });

  final List<String> ids;
  final int index;

  /// Set when the preview sits beside the card list: moving to another card
  /// selects it there instead, and the list shows the new card.
  final ValueChanged<int>? onIndexChanged;

  @override
  ConsumerState<CardPreviewScreen> createState() => _CardPreviewScreenState();
}

class _CardPreviewScreenState extends ConsumerState<CardPreviewScreen> {
  late int _index = widget.index;
  bool _revealed = false;
  int? _choice;

  void _go(int delta) {
    if (widget.onIndexChanged case final select?) {
      select(_index + delta);
      return;
    }
    setState(() {
      _index += delta;
      _revealed = false;
      _choice = null;
    });
  }

  Future<void> _setFlag(String cardId, bool flagged) async {
    final t = Strings.of(context)!;
    final cards = ref.read(cardRepositoryProvider);
    if (flagged) {
      await cards.setStatus(cardId, 'flagged');
    } else {
      await cards.restore(cardId);
    }
    if (!mounted) return;
    ref.invalidate(loadedCardProvider(cardId));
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
        // Beside the list there is no screen to go back from.
        automaticallyImplyLeading: widget.onIndexChanged == null,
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
                graded: false,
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
