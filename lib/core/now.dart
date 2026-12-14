import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// The current time for values that depend on it, such as the number of
/// cards due now. It moves on every minute while the app is in the
/// foreground and right away when the app comes back to it, so a screen
/// that watches it does not keep counts from the time it was built.
///
/// The time comes from [clockProvider]. Tests advance a fixed clock and then
/// pump [NowNotifier.interval], send [AppLifecycleState.resumed] or call
/// [NowNotifier.refresh].
final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

class NowNotifier extends Notifier<DateTime> with WidgetsBindingObserver {
  static const interval = Duration(minutes: 1);

  Timer? _timer;

  @override
  DateTime build() {
    final clock = ref.watch(clockProvider);
    final binding = WidgetsBinding.instance..addObserver(this);
    ref.onDispose(() {
      binding.removeObserver(this);
      _stop();
    });
    if (_inForeground(binding.lifecycleState)) _start();
    return clock.now();
  }

  /// Reads the clock again. Listeners hear about it when the time changed.
  void refresh() => state = ref.read(clockProvider).now();

  @override
  bool updateShouldNotify(DateTime previous, DateTime next) => previous != next;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Here `state` is the app's lifecycle state, not the time.
    if (state == AppLifecycleState.resumed) {
      refresh();
      _start();
    } else if (!_inForeground(state)) {
      // Nothing is shown, so nothing needs the time until the app is back.
      _stop();
    }
  }

  static bool _inForeground(AppLifecycleState? lifecycle) =>
      lifecycle == null ||
      lifecycle == AppLifecycleState.resumed ||
      lifecycle == AppLifecycleState.inactive;

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => refresh());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }
}
