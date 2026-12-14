import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/clock.dart';
import '../../../core/db/database.dart';
import '../domain/scheduler.dart';
import '../domain/session_planner.dart';

/// What the learner did with the current card.
enum Outcome {
  again,
  hard,
  good,
  easy,
  skip,
  flag;

  Grade? get grade => switch (this) {
    Outcome.again => Grade.again,
    Outcome.hard => Grade.hard,
    Outcome.good => Grade.good,
    Outcome.easy => Grade.easy,
    _ => null,
  };
}

/// A stored session with its decoded queue.
class StudySession {
  StudySession(this.row) : queue = decodeQueue(row.queue);

  final Session row;
  final List<String> queue;

  String get id => row.sessionId;
  bool get isInterview => row.mode == 'interview';
  int get index => row.currentIndex;
  bool get finished => row.status != 'active' || index >= queue.length;
  String? get currentCardId => finished ? null : queue[index];

  static List<String> decodeQueue(String json) =>
      (jsonDecode(json) as List).cast<String>();
}

class SessionSummary {
  const SessionSummary({
    required this.counts,
    required this.duration,
    required this.dueLeft,
    this.nextDueUtc,
  });

  final Map<Outcome, int> counts;

  /// Study time: each pause between answers counts up to five minutes.
  final Duration duration;

  /// Cards in the same scope that are still due now.
  final int dueLeft;
  final DateTime? nextDueUtc;

  int get answered => counts.entries
      .where((e) => e.key.grade != null)
      .fold(0, (sum, e) => sum + e.value);
}

class ProgressStats {
  const ProgressStats({
    required this.fresh,
    required this.learning,
    required this.flagged,
    required this.reviewsToday,
    required this.totalReviews,
    required this.streakDays,
    required this.forecast,
  });

  final int fresh;
  final int learning;
  final int flagged;
  final int reviewsToday;
  final int totalReviews;
  final int streakDays;

  /// Cards due on each of the next 7 local days; overdue count as today.
  final List<int> forecast;
}

const _graded = ['again', 'hard', 'good', 'easy'];

/// The longest pause between two answers that counts as study time.
/// Sessions can be resumed days later; such breaks count only up to it.
const _longestPause = Duration(minutes: 5);

/// Statuses of cards that sessions may schedule. Archived cards belong to an
/// older version and flagged ones were put aside by the learner.
const _schedulable = ['new', 'active'];

class SessionRepository {
  SessionRepository(this.db, {this.clock = const SystemClock()});

  final AppDatabase db;
  final Clock clock;

  DateTime get _now => clock.now().toUtc();

  SimpleSelectStatement<$CardsTable, StudyCard> _studyable(int? repoId) =>
      db.select(db.cards)..where((c) {
        var e =
            c.status.isIn(_schedulable) &
            existsQuery(
              db.select(db.sources)..where(
                (s) =>
                    s.repoId.equalsExp(c.repoId) &
                    s.blobSha.equalsExp(c.blobSha),
              ),
            );
        if (repoId != null) e = e & c.repoId.equals(repoId);
        return e;
      });

  static PlanCandidate _candidate(StudyCard c) => PlanCandidate(
    cardId: c.cardId,
    repoId: c.repoId,
    path: c.path,
    status: c.status,
    startLine: c.startLine,
    endLine: c.endLine,
    kind: c.kind,
    dueUtc: c.dueUtc?.toUtc(),
  );

  /// Cards that can be studied offline: new or scheduled, with stored text.
  Future<List<PlanCandidate>> candidates({int? repoId}) async =>
      (await _studyable(repoId).get()).map(_candidate).toList();

  Stream<List<PlanCandidate>> watchCandidates({int? repoId}) =>
      _studyable(repoId).watch().map((rows) => rows.map(_candidate).toList());

  /// Starts a session of up to [size] cards and returns its id, or null when
  /// nothing can be studied. An unfinished session is abandoned.
  Future<String?> start({
    int? repoId,
    int size = 5,
    String mode = 'study',
    Set<String>? kinds,
  }) => db.transaction(() async {
    final now = _now;
    final queue = planSession(
      (await candidates(repoId: repoId))
          .where((c) => kinds == null || kinds.contains(c.kind)),
      now: now,
      seed: '${now.millisecondsSinceEpoch}',
      size: size,
    );
    if (queue.isEmpty) return null;
    await (db.update(db.sessions)..where((s) => s.status.equals('active')))
        .write(const SessionsCompanion(status: Value('abandoned')));
    // Time based, but unique even if the clock repeats or goes back.
    var micros = now.microsecondsSinceEpoch;
    while (await session('s$micros') != null) {
      micros++;
    }
    final id = 's$micros';
    await db
        .into(db.sessions)
        .insert(
          SessionsCompanion.insert(
            sessionId: id,
            repoId: Value(repoId),
            mode: mode,
            queue: jsonEncode(queue),
            status: 'active',
            startedAtUtc: now,
          ),
        );
    return id;
  });

  SimpleSelectStatement<$SessionsTable, Session> _active() =>
      db.select(db.sessions)
        ..where((s) => s.status.equals('active'))
        ..orderBy([(s) => OrderingTerm.desc(s.startedAtUtc)])
        ..limit(1);

  Stream<StudySession?> watchActive() => _active().watchSingleOrNull().map(
    (row) => row == null ? null : StudySession(row),
  );

  /// The unfinished session, which [start] would abandon.
  Future<StudySession?> active() async {
    final row = await _active().getSingleOrNull();
    return row == null ? null : StudySession(row);
  }

  Stream<StudySession?> watchSession(String id) =>
      (db.select(db.sessions)..where((s) => s.sessionId.equals(id)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : StudySession(row));

  Future<StudySession?> session(String id) async {
    final row = await (db.select(
      db.sessions,
    )..where((s) => s.sessionId.equals(id))).getSingleOrNull();
    return row == null ? null : StudySession(row);
  }

  /// Records the answer for [position] in one transaction: the review, the
  /// new schedule and the queue index. Returns false when [position] was
  /// already answered, so a double tap is stored once.
  ///
  /// A card that was archived or flagged after the session started keeps
  /// its status and schedule: the answer is recorded for the session, but
  /// it does not bring the card back.
  Future<bool> answer(String sessionId, int position, Outcome outcome) =>
      db.transaction(() async {
        final current = await session(sessionId);
        if (current == null || current.finished || current.index != position) {
          return false;
        }
        final cardId = current.queue[position];
        final card = await (db.select(
          db.cards,
        )..where((c) => c.cardId.equals(cardId))).getSingleOrNull();
        final now = _now;
        var due = card?.dueUtc ?? now;
        var step = card?.step ?? 0;
        final grade = outcome.grade;
        final studyable = card != null && _schedulable.contains(card.status);
        if (studyable && grade != null) {
          final next = schedule(grade, card.step, clock.now());
          due = next.dueUtc;
          step = next.step;
          await (db.update(
            db.cards,
          )..where((c) => c.cardId.equals(cardId))).write(
            CardsCompanion(
              status: const Value('active'),
              dueUtc: Value(due),
              step: Value(step),
              reps: Value(card.reps + 1),
              lapses: Value(
                card.lapses +
                    (grade == Grade.again && card.status == 'active' ? 1 : 0),
              ),
              lastGrade: Value(grade.name),
              lastReviewUtc: Value(now),
            ),
          );
        } else if (studyable && outcome == Outcome.flag) {
          await (db.update(db.cards)..where((c) => c.cardId.equals(cardId)))
              .write(const CardsCompanion(status: Value('flagged')));
        }
        await db
            .into(db.reviews)
            .insert(
              ReviewsCompanion.insert(
                cardId: cardId,
                grade: outcome.name,
                atUtc: now,
                dueUtc: due,
                step: step,
                sessionId: Value(sessionId),
                position: Value(position),
              ),
            );
        // A forgotten card comes back once at the end of the session.
        final queue = [...current.queue];
        if (studyable &&
            outcome == Outcome.again &&
            queue.where((id) => id == cardId).length < 2) {
          queue.add(cardId);
        }
        final next = position + 1;
        final done = next >= queue.length;
        await (db.update(
          db.sessions,
        )..where((s) => s.sessionId.equals(sessionId))).write(
          SessionsCompanion(
            queue: Value(jsonEncode(queue)),
            currentIndex: Value(next),
            status: Value(done ? 'finished' : 'active'),
            finishedAtUtc: Value(done ? now : null),
          ),
        );
        return true;
      });

  /// Takes cards that can no longer be studied (archived, flagged or
  /// deleted) out of the rest of every unfinished session, for example
  /// after an update archived them. A session with nothing left to study is
  /// abandoned.
  Future<void> dropUnstudyableCards() => db.transaction(() async {
    final rows = await (db.select(
      db.sessions,
    )..where((s) => s.status.equals('active'))).get();
    for (final row in rows) {
      final session = StudySession(row);
      final answered = session.queue.take(session.index).toList();
      final rest = session.queue.skip(session.index).toList();
      if (rest.isEmpty) continue;
      final studyable = await (db.select(
        db.cards,
      )..where((c) => c.cardId.isIn(rest) & c.status.isIn(_schedulable))).get();
      final keep = {for (final c in studyable) c.cardId};
      final left = [
        for (final id in rest)
          if (keep.contains(id)) id,
      ];
      if (left.length == rest.length) continue;
      await (db.update(
        db.sessions,
      )..where((s) => s.sessionId.equals(session.id))).write(
        SessionsCompanion(
          queue: Value(jsonEncode([...answered, ...left])),
          status: left.isEmpty
              ? const Value('abandoned')
              : const Value.absent(),
          finishedAtUtc: left.isEmpty ? Value(_now) : const Value.absent(),
        ),
      );
    }
  });

  /// Takes back the report of the card at [position] while it is still the
  /// last answer of the session: the review is removed, the card can be
  /// studied again and the session shows it once more. Returns false when
  /// the session moved on or another session was started since.
  Future<bool> undoFlag(String sessionId, int position) => db.transaction(
    () async {
      final current = await session(sessionId);
      if (current == null ||
          current.row.status == 'abandoned' ||
          current.index != position + 1) {
        return false;
      }
      final review =
          await (db.select(db.reviews)..where(
                (r) =>
                    r.sessionId.equals(sessionId) & r.position.equals(position),
              ))
              .getSingleOrNull();
      final other =
          await (db.select(db.sessions)..where(
                (s) =>
                    s.status.equals('active') &
                    s.sessionId.equals(sessionId).not(),
              ))
              .get();
      if (review == null ||
          review.grade != Outcome.flag.name ||
          other.isNotEmpty) {
        return false;
      }
      await (db.delete(
        db.reviews,
      )..where((r) => r.reviewId.equals(review.reviewId))).go();
      await db.customUpdate(
        "UPDATE cards SET status = CASE WHEN reps > 0 THEN 'active' "
        "ELSE 'new' END WHERE card_id = ? AND status = 'flagged'",
        variables: [Variable.withString(review.cardId)],
        updates: {db.cards},
      );
      await (db.update(
        db.sessions,
      )..where((s) => s.sessionId.equals(sessionId))).write(
        SessionsCompanion(
          currentIndex: Value(position),
          status: const Value('active'),
          finishedAtUtc: const Value(null),
        ),
      );
      return true;
    },
  );

  Future<void> abandon(String sessionId) =>
      (db.update(db.sessions)..where(
            (s) => s.sessionId.equals(sessionId) & s.status.equals('active'),
          ))
          .write(
            SessionsCompanion(
              status: const Value('abandoned'),
              finishedAtUtc: Value(_now),
            ),
          );

  Future<SessionSummary> summary(String sessionId) async {
    final s = (await session(sessionId))!;
    final reviews =
        await (db.select(db.reviews)
              ..where((r) => r.sessionId.equals(sessionId))
              ..orderBy([(r) => OrderingTerm.asc(r.position)]))
            .get();
    final counts = <Outcome, int>{};
    for (final r in reviews) {
      final o = Outcome.values.byName(r.grade);
      counts[o] = (counts[o] ?? 0) + 1;
    }
    final end =
        s.row.finishedAtUtc ?? (reviews.isEmpty ? _now : reviews.last.atUtc);
    var duration = Duration.zero;
    var previous = s.row.startedAtUtc;
    for (final at in [for (final r in reviews) r.atUtc, end]) {
      final pause = at.difference(previous);
      if (pause > Duration.zero) {
        duration += pause > _longestPause ? _longestPause : pause;
      }
      previous = at;
    }
    final now = _now;
    final scope = await candidates(repoId: s.row.repoId);
    DateTime? nextDue;
    for (final c in scope) {
      final due = c.dueUtc;
      if (c.status == 'active' && due != null && due.isAfter(now)) {
        if (nextDue == null || due.isBefore(nextDue)) nextDue = due;
      }
    }
    return SessionSummary(
      counts: counts,
      duration: duration,
      dueLeft: countToday(scope, now).due,
      nextDueUtc: nextDue,
    );
  }

  /// Blobs used by the unfinished session, kept when trimming the cache.
  Future<Set<String>> activeBlobs() async {
    final row =
        await (db.select(db.sessions)
              ..where((s) => s.status.equals('active'))
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return const {};
    final active = StudySession(row);
    final rows = await (db.select(
      db.cards,
    )..where((c) => c.cardId.isIn(active.queue))).get();
    return {for (final c in rows) c.blobSha};
  }

  // Notes: one own note per card.

  Future<Note?> note(String cardId) =>
      (db.select(db.notes)
            ..where((n) => n.cardId.equals(cardId))
            ..orderBy([(n) => OrderingTerm.desc(n.updatedAtUtc)])
            ..limit(1))
          .getSingleOrNull();

  Stream<Note?> watchNote(String cardId) =>
      (db.select(db.notes)
            ..where((n) => n.cardId.equals(cardId))
            ..orderBy([(n) => OrderingTerm.desc(n.updatedAtUtc)])
            ..limit(1))
          .watchSingleOrNull();

  Future<void> saveNote(
    String cardId,
    String body, {
    String? sessionId,
  }) => db.transaction(() async {
    final text = body.trim();
    final existing = await note(cardId);
    if (text.isEmpty) {
      await (db.delete(db.notes)..where((n) => n.cardId.equals(cardId))).go();
      return;
    }
    final now = _now;
    if (existing == null) {
      await db
          .into(db.notes)
          .insert(
            NotesCompanion.insert(
              cardId: cardId,
              sessionId: Value(sessionId),
              body: text,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    } else {
      await (db.update(db.notes)..where((n) => n.id.equals(existing.id))).write(
        NotesCompanion(body: Value(text), updatedAtUtc: Value(now)),
      );
    }
  });

  Stream<ProgressStats> watchProgress() =>
      db.select(db.cards).watch().asyncMap((cards) async {
        final reviews =
            await (db.selectOnly(db.reviews)
                  ..addColumns([db.reviews.atUtc])
                  ..where(db.reviews.grade.isIn(_graded)))
                .map((r) => r.read(db.reviews.atUtc)!)
                .get();
        final now = clock.now();
        final today = _day(now);
        final days = {for (final at in reviews) _day(at)};
        var streak = 0;
        var cursor = days.contains(today)
            ? today
            : today.subtract(const Duration(days: 1));
        while (days.contains(cursor)) {
          streak++;
          cursor = cursor.subtract(const Duration(days: 1));
        }
        final forecast = List.filled(7, 0);
        var fresh = 0;
        var learning = 0;
        var flagged = 0;
        for (final c in cards) {
          switch (c.status) {
            case 'new':
              fresh++;
            case 'flagged':
              flagged++;
            case 'active':
              learning++;
              final due = c.dueUtc;
              if (due != null) {
                final offset = math.max(0, calendarDaysBetween(now, due));
                if (offset < 7) forecast[offset]++;
              }
          }
        }
        return ProgressStats(
          fresh: fresh,
          learning: learning,
          flagged: flagged,
          reviewsToday: reviews.where((at) => _day(at) == today).length,
          totalReviews: reviews.length,
          streakDays: streak,
          forecast: forecast,
        );
      });

  /// Local calendar day as a UTC date, so comparisons ignore time zones.
  static DateTime _day(DateTime t) {
    final l = t.toLocal();
    return DateTime.utc(l.year, l.month, l.day);
  }
}
