import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/now.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late FixedClock clock;
  late ProviderContainer container;
  late List<DateTime> seen;

  // Inside testWidgets, so that the timer runs on the test's fake time.
  void start() {
    clock = FixedClock(DateTime.utc(2026, 6, 1, 18));
    container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(clock)],
    );
    seen = [];
    container.listen(nowProvider, (_, now) => seen.add(now));
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('the time moves on every minute', (tester) async {
    start();
    expect(container.read(nowProvider), DateTime.utc(2026, 6, 1, 18));

    clock.advance(const Duration(seconds: 50));
    await tester.pump(const Duration(seconds: 50));
    expect(seen, isEmpty, reason: 'not a minute yet');
    await tester.pump(const Duration(seconds: 10));
    expect(seen, [DateTime.utc(2026, 6, 1, 18, 0, 50)]);

    await tester.pump(NowNotifier.interval);
    expect(seen, hasLength(1), reason: 'the clock did not move');
    container.dispose();
  });

  testWidgets('the time stays still in the background and moves on return', (
    tester,
  ) async {
    start();
    container.read(nowProvider);
    lifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    clock.advance(const Duration(hours: 3));
    await tester.pump(const Duration(hours: 3));
    expect(seen, isEmpty);

    lifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    expect(seen, [DateTime.utc(2026, 6, 1, 21)]);

    clock.advance(const Duration(minutes: 1));
    await tester.pump(NowNotifier.interval);
    expect(seen.last, DateTime.utc(2026, 6, 1, 21, 1));
    container.dispose();
  });

  testWidgets('refresh reads the clock again', (tester) async {
    start();
    container.read(nowProvider);
    clock.advance(const Duration(seconds: 5));
    container.read(nowProvider.notifier).refresh();
    expect(container.read(nowProvider), DateTime.utc(2026, 6, 1, 18, 0, 5));
    expect(seen, hasLength(1));
    container.dispose();
  });
}
