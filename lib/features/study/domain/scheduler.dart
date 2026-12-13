import 'dart:math' as math;

/// Self-assessment after revealing a card.
enum Grade { again, hard, good, easy }

/// Interval in days for each level.
const reviewIntervalsDays = [3, 7, 14, 30];
const maxStep = 3;
const againDelay = Duration(minutes: 10);

class ScheduleResult {
  const ScheduleResult(this.dueUtc, this.step);

  final DateTime dueUtc;
  final int step;
}

/// Next due date and level. Days are counted on the local calendar and the
/// result is stored in UTC, so a card due "tomorrow" is available from local
/// midnight regardless of the time of the answer.
ScheduleResult schedule(Grade grade, int step, DateTime now) {
  final current = step.clamp(0, maxStep);
  final local = now.toLocal();
  DateTime inDays(int days) =>
      DateTime(local.year, local.month, local.day + days).toUtc();
  return switch (grade) {
    Grade.again => ScheduleResult(now.toUtc().add(againDelay), 0),
    Grade.hard => ScheduleResult(inDays(1), current),
    Grade.good => ScheduleResult(
      inDays(reviewIntervalsDays[current]),
      math.min(current + 1, maxStep),
    ),
    Grade.easy => ScheduleResult(
      inDays(reviewIntervalsDays[math.min(current + 1, maxStep)]),
      math.min(current + 2, maxStep),
    ),
  };
}

/// Calendar days between local dates of [from] and [to].
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
