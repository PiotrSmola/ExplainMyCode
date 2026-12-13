import 'package:explain_my_code/features/study/domain/scheduler.dart';
import 'package:explain_my_code/features/study/domain/session_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 3, 10, 21, 30);
  DateTime localDay(int offset) => DateTime(2026, 3, 10 + offset).toUtc();

  test('again resets the level and comes back in 10 minutes', () {
    final r = schedule(Grade.again, 2, now);
    expect(r.step, 0);
    expect(r.dueUtc, now.toUtc().add(const Duration(minutes: 10)));
    expect(r.dueUtc.isUtc, isTrue);
  });

  test('hard is due tomorrow at local midnight and keeps the level', () {
    final r = schedule(Grade.hard, 2, now);
    expect(r.step, 2);
    expect(r.dueUtc, localDay(1));
  });

  test('know it uses the interval of the level and moves up by one', () {
    expect(schedule(Grade.good, 0, now).dueUtc, localDay(3));
    expect(schedule(Grade.good, 0, now).step, 1);
    expect(schedule(Grade.good, 1, now).dueUtc, localDay(7));
    expect(schedule(Grade.good, 2, now).dueUtc, localDay(14));
    expect(schedule(Grade.good, 3, now).dueUtc, localDay(30));
    expect(schedule(Grade.good, 3, now).step, 3);
  });

  test('easy takes the next interval and moves up by two, capped at 3', () {
    expect(schedule(Grade.easy, 0, now).dueUtc, localDay(7));
    expect(schedule(Grade.easy, 0, now).step, 2);
    expect(schedule(Grade.easy, 2, now).dueUtc, localDay(30));
    expect(schedule(Grade.easy, 2, now).step, 3);
    expect(schedule(Grade.easy, 9, now).step, 3);
  });

  test('calendar days ignore the time of day', () {
    expect(calendarDaysBetween(now, localDay(1)), 1);
    expect(
      calendarDaysBetween(DateTime(2026, 3, 10, 23, 59), DateTime(2026, 3, 11)),
      1,
    );
    expect(calendarDaysBetween(now, now), 0);
  });

  group('planSession', () {
    PlanCandidate card(
      String id,
      String path,
      int line, {
      String status = 'new',
      DateTime? due,
      int? end,
    }) => PlanCandidate(
      cardId: id,
      repoId: 1,
      path: path,
      status: status,
      startLine: line,
      endLine: end ?? line + 4,
      dueUtc: due,
    );
    final t0 = DateTime.utc(2026, 3, 10, 12);

    test('due reviews come first, oldest first, then new cards', () {
      final cards = [
        card('n1', 'a.dart', 1),
        card(
          'd2',
          'b.dart',
          1,
          status: 'active',
          due: t0.subtract(const Duration(hours: 1)),
        ),
        card(
          'd1',
          'c.dart',
          1,
          status: 'active',
          due: t0.subtract(const Duration(days: 2)),
        ),
        card(
          'later',
          'd.dart',
          1,
          status: 'active',
          due: t0.add(const Duration(hours: 1)),
        ),
      ];
      final plan = planSession(cards, now: t0, seed: 'x');
      expect(plan.take(2), ['d1', 'd2']);
      expect(plan, contains('n1'));
      expect(plan, isNot(contains('later')));
    });

    test('files take turns and the same lines appear once', () {
      final cards = [
        for (var i = 0; i < 6; i++) card('a$i', 'a.dart', i * 10),
        card('a0-explain', 'a.dart', 0),
        card('b0', 'b.dart', 1),
        card('c0', 'c.dart', 1),
      ];
      final plan = planSession(cards, now: t0, seed: 'seed', size: 5);
      expect(plan, hasLength(5));
      expect(plan, containsAll(['b0', 'c0']));
      expect(plan.where((id) => id.startsWith('a0')), hasLength(1));
    });

    test('a small pool gives a shorter session and the seed is stable', () {
      final cards = [card('x', 'a.dart', 1), card('y', 'b.dart', 1)];
      expect(planSession(cards, now: t0, seed: 's'), hasLength(2));
      final many = [for (var i = 0; i < 20; i++) card('c$i', 'f$i.dart', 1)];
      expect(
        planSession(many, now: t0, seed: 'same'),
        planSession(many, now: t0, seed: 'same'),
      );
    });
  });
}
