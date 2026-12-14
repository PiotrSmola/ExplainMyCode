import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';

void main() {
  late AppDatabase db;
  late SessionRepository sessions;
  late CardRepository cards;
  final clock = FixedClock(DateTime(2026, 4, 2, 9));

  setUp(() async {
    clock.value = DateTime(2026, 4, 2, 9);
    db = memoryDatabase();
    final library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
    sessions = SessionRepository(db, clock: clock);
  });
  tearDown(() => db.close());

  test('nothing to study gives no session', () async {
    expect(await sessions.start(), isNull);
  });

  test('a full session schedules cards and survives a restart', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final id = (await sessions.start(size: 5))!;
    var s = (await sessions.session(id))!;
    expect(s.queue, hasLength(5));
    expect(s.queue.toSet(), hasLength(5));

    expect(await sessions.answer(id, 0, Outcome.good), isTrue);
    // A second tap on the same card is ignored.
    expect(await sessions.answer(id, 0, Outcome.easy), isFalse);
    final first = (await cards.card(s.queue[0]))!;
    expect(first.status, 'active');
    expect(first.step, 1);
    expect(first.reps, 1);
    expect(first.dueUtc!.toUtc(), DateTime(2026, 4, 5).toUtc());

    // Restart: a new repository instance on the same database.
    final again = SessionRepository(db, clock: clock);
    final active = (await again.watchActive().first)!;
    expect(active.id, id);
    expect(active.index, 1);

    expect(await again.answer(id, 1, Outcome.again), isTrue);
    s = (await again.session(id))!;
    expect(s.queue, hasLength(6), reason: 'forgotten card comes back once');
    expect(s.queue.last, s.queue[1]);
    expect(await again.answer(id, 2, Outcome.skip), isTrue);
    expect(await again.answer(id, 3, Outcome.flag), isTrue);
    expect((await cards.card(s.queue[3]))!.status, 'flagged');
    expect(await again.answer(id, 4, Outcome.hard), isTrue);
    clock.advance(const Duration(minutes: 3));
    expect(await again.answer(id, 5, Outcome.good), isTrue);

    s = (await again.session(id))!;
    expect(s.finished, isTrue);
    expect(await again.watchActive().first, isNull);
    final summary = await again.summary(id);
    expect(summary.answered, 4);
    expect(summary.counts[Outcome.skip], 1);
    expect(summary.counts[Outcome.flag], 1);
    expect(summary.duration, const Duration(minutes: 3));

    final skipped = (await cards.card(s.queue[2]))!;
    expect(skipped.status, 'new', reason: 'skip does not schedule');
  });

  test('due reviews return on their day and flagged cards stay out', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final id = (await sessions.start(size: 3))!;
    final queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.hard);
    await sessions.answer(id, 1, Outcome.flag);
    await sessions.answer(id, 2, Outcome.good);

    clock.value = DateTime(2026, 4, 3, 0, 1);
    final next = (await sessions.start(size: 10))!;
    final planned = (await sessions.session(next))!.queue;
    expect(planned.first, queue[0], reason: 'hard card due today comes first');
    expect(planned, isNot(contains(queue[1])));
    expect(planned, isNot(contains(queue[2])));
  });

  test('starting a new session abandons the unfinished one', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final a = (await sessions.start(size: 3))!;
    clock.advance(const Duration(seconds: 1));
    final b = (await sessions.start(size: 3))!;
    expect((await sessions.session(a))!.row.status, 'abandoned');
    expect((await sessions.watchActive().first)!.id, b);
    await sessions.abandon(b);
    expect(await sessions.watchActive().first, isNull);
  });

  test('answering keeps cards archived or flagged after the start', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final id = (await sessions.start(size: 3))!;
    final queue = (await sessions.session(id))!.queue;
    // An update archives the first card and the second one is flagged in
    // the card browser; then the session is resumed.
    await cards.setStatus(queue[0], 'archived');
    await cards.setStatus(queue[1], 'flagged');
    final before = (await cards.card(queue[1]))!;

    expect(await sessions.answer(id, 0, Outcome.again), isTrue);
    expect(await sessions.answer(id, 1, Outcome.good), isTrue);

    final archived = (await cards.card(queue[0]))!;
    expect(archived.status, 'archived');
    expect(archived.reps, 0);
    final flagged = (await cards.card(queue[1]))!;
    expect(flagged.status, 'flagged');
    expect(flagged.reps, before.reps);
    expect(flagged.dueUtc, before.dueUtc);
    expect(
      (await sessions.session(id))!.queue,
      queue,
      reason: 'a card that is not studied any more does not come back',
    );
    final candidates = (await sessions.candidates()).map((c) => c.cardId);
    expect(candidates, isNot(contains(queue[0])));
    expect(candidates, isNot(contains(queue[1])));
    final summary = await sessions.summary(id);
    expect(summary.counts[Outcome.again], 1);
    expect(summary.counts[Outcome.good], 1);
  });

  test('cards that cannot be studied leave an unfinished session', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final id = (await sessions.start(size: 3))!;
    final queue = (await sessions.session(id))!.queue;
    expect(await sessions.answer(id, 0, Outcome.good), isTrue);
    await cards.setStatus(queue[0], 'archived');
    await cards.setStatus(queue[2], 'flagged');

    await sessions.dropUnstudyableCards();
    var session = (await sessions.session(id))!;
    expect(session.queue, [queue[0], queue[1]], reason: 'answers stay');
    expect(session.index, 1);
    expect(session.row.status, 'active');

    await cards.setStatus(queue[1], 'archived');
    await sessions.dropUnstudyableCards();
    session = (await sessions.session(id))!;
    expect(session.row.status, 'abandoned');
    expect(session.row.finishedAtUtc, isNotNull);
    expect(await sessions.watchActive().first, isNull);
  });

  test('session time leaves out long breaks', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    final id = (await sessions.start(size: 3))!;
    clock.advance(const Duration(minutes: 1));
    expect(await sessions.answer(id, 0, Outcome.good), isTrue);
    // The app was closed overnight before the session was resumed.
    clock.advance(const Duration(hours: 14));
    expect(await sessions.answer(id, 1, Outcome.good), isTrue);
    clock.advance(const Duration(minutes: 2));
    expect(await sessions.answer(id, 2, Outcome.hard), isTrue);

    final summary = await sessions.summary(id);
    expect(summary.duration, const Duration(minutes: 8));
  });

  test('notes are saved, updated and removed when emptied', () async {
    await sessions.saveNote('card1', '  My words  ');
    expect((await sessions.note('card1'))!.body, 'My words');
    await sessions.saveNote('card1', 'Better words');
    expect((await sessions.note('card1'))!.body, 'Better words');
    expect(await db.select(db.notes).get(), hasLength(1));
    await sessions.saveNote('card1', '   ');
    expect(await sessions.note('card1'), isNull);
  });

  test('progress counts reviews, streak and forecast', () async {
    await installSampleProject(LibraryRepository(db, clock: clock), cards);
    var id = (await sessions.start(size: 2))!;
    await sessions.answer(id, 0, Outcome.good);
    await sessions.answer(id, 1, Outcome.hard);
    clock.value = DateTime(2026, 4, 3, 10);
    id = (await sessions.start(size: 1))!;
    await sessions.answer(id, 0, Outcome.easy);

    final stats = await sessions.watchProgress().first;
    expect(stats.totalReviews, 3);
    expect(stats.reviewsToday, 1);
    expect(stats.streakDays, 2);
    // Day 2 starts with the card rated hard the day before.
    expect(stats.learning, 2);
    expect(stats.forecast[2], 1, reason: 'know it on day 1 → due in 3 days');
    expect(
      stats.forecast.reduce((a, b) => a + b),
      1,
      reason: 'easy from level 0 → 7 days, outside the window',
    );
  });
}
