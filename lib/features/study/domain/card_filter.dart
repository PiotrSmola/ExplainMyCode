import '../../../core/db/database.dart';
import 'cards.dart';

/// Which cards the browser shows.
enum CardStatusFilter { all, due, fresh, learned, flagged }

class CardFilter {
  const CardFilter({
    this.query = '',
    this.status = CardStatusFilter.all,
    this.kind,
  });

  final String query;
  final CardStatusFilter status;

  /// Null shows every kind.
  final CardKind? kind;

  bool get isEmpty =>
      query.trim().isEmpty && status == CardStatusFilter.all && kind == null;

  CardFilter copyWith({
    String? query,
    CardStatusFilter? status,
    CardKind? kind,
    bool clearKind = false,
  }) => CardFilter(
    query: query ?? this.query,
    status: status ?? this.status,
    kind: clearKind ? null : (kind ?? this.kind),
  );
}

bool _isDue(StudyCard c, DateTime now) =>
    c.status == 'active' && c.dueUtc != null && !c.dueUtc!.isAfter(now);

bool matchesStatus(StudyCard c, CardStatusFilter status, DateTime now) =>
    switch (status) {
      CardStatusFilter.all => c.status != 'flagged',
      CardStatusFilter.due => _isDue(c, now),
      CardStatusFilter.fresh => c.status == 'new',
      CardStatusFilter.learned => c.status == 'active' && !_isDue(c, now),
      CardStatusFilter.flagged => c.status == 'flagged',
    };

/// Cards matching [filter]. The query is compared, ignoring case, with the
/// path, the card label and the kind name given by [kindLabel]. The label
/// of a locate card is its answer, so it is not searched.
List<StudyCard> filterCards(
  List<StudyCard> cards,
  CardFilter filter, {
  required DateTime now,
  String Function(CardKind kind)? kindLabel,
}) {
  final words = filter.query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  return [
    for (final c in cards)
      if (matchesStatus(c, filter.status, now) &&
          (filter.kind == null || c.kind == filter.kind!.name) &&
          (words.isEmpty || _matchesWords(c, words, kindLabel)))
        c,
  ];
}

bool _matchesWords(
  StudyCard c,
  List<String> words,
  String Function(CardKind kind)? kindLabel,
) {
  final kind = CardKind.values.byName(c.kind);
  final haystack = [
    c.path,
    if (kind != CardKind.locate) CardPayload.fromJson(c.payload).label,
    kind.name,
    if (kindLabel != null) kindLabel(kind),
  ].join('\n').toLowerCase();
  return words.every(haystack.contains);
}
