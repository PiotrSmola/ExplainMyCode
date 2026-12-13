import '../../../core/hash.dart';

/// Minimal view of a card needed to plan a session.
class PlanCandidate {
  const PlanCandidate({
    required this.cardId,
    required this.repoId,
    required this.path,
    required this.status,
    required this.startLine,
    required this.endLine,
    this.kind = 'recall',
    this.dueUtc,
  });

  final String cardId;
  final int repoId;
  final String path;

  /// new or active.
  final String status;
  final int startLine;
  final int endLine;
  final String kind;
  final DateTime? dueUtc;

  /// Different card kinds on the same lines share a spot.
  String get spot => '$path#$startLine-$endLine';

  bool isDue(DateTime now) =>
      status == 'active' && dueUtc != null && !dueUtc!.isAfter(now);
}

class StudyCounts {
  const StudyCounts({required this.due, required this.fresh});

  final int due;
  final int fresh;
}

StudyCounts countToday(Iterable<PlanCandidate> cards, DateTime now) {
  var due = 0;
  var fresh = 0;
  for (final c in cards) {
    if (c.isDue(now)) due++;
    if (c.status == 'new') fresh++;
  }
  return StudyCounts(due: due, fresh: fresh);
}

/// Picks up to [size] cards: overdue reviews first (oldest due first), then
/// new cards. Files are taken in turns so one file does not fill the whole
/// session, and the same lines never appear twice.
List<String> planSession(
  Iterable<PlanCandidate> cards, {
  required DateTime now,
  required String seed,
  int size = 5,
}) {
  final due = cards.where((c) => c.isDue(now)).toList()
    ..sort((a, b) {
      final byDue = a.dueUtc!.compareTo(b.dueUtc!);
      return byDue != 0 ? byDue : a.cardId.compareTo(b.cardId);
    });
  final fresh = cards.where((c) => c.status == 'new').toList()
    ..sort((a, b) {
      final byPath = a.path.compareTo(b.path);
      if (byPath != 0) return byPath;
      final byLine = a.startLine.compareTo(b.startLine);
      return byLine != 0 ? byLine : a.cardId.compareTo(b.cardId);
    });

  final picked = <String>[];
  final spots = <String>{};
  void take(List<PlanCandidate> pool, {required bool shuffleFiles}) {
    final byFile = <String, List<PlanCandidate>>{};
    for (final c in pool) {
      (byFile[c.path] ??= []).add(c);
    }
    var files = byFile.keys.toList();
    if (shuffleFiles) files = SeededRandom(seed).shuffled(files);
    final cursors = {for (final f in files) f: 0};
    var progress = true;
    while (picked.length < size && progress) {
      progress = false;
      for (final file in files) {
        if (picked.length >= size) return;
        final list = byFile[file]!;
        var i = cursors[file]!;
        while (i < list.length && !spots.add(list[i].spot)) {
          i++;
        }
        if (i < list.length) {
          picked.add(list[i].cardId);
          progress = true;
          i++;
        }
        cursors[file] = i;
      }
    }
  }

  take(due, shuffleFiles: false);
  take(fresh, shuffleFiles: true);
  return picked;
}
