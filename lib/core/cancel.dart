import 'dart:async';

import 'package:flutter/foundation.dart';

/// Cooperative cancellation for long operations such as downloads.
class CancelToken {
  final _completer = Completer<void>();
  final _listeners = <_Listener>{};

  bool get isCancelled => _completer.isCompleted;

  /// Completes when the token is cancelled. A callback added here stays,
  /// with everything it refers to, as long as the token is not cancelled;
  /// [onCancel] can be taken back once the work is done.
  Future<void> get whenCancelled => _completer.future;

  /// Calls [listener] once the token is cancelled, unless the returned
  /// function was called before to remove it. Like a callback on
  /// [whenCancelled], it runs after [cancel] returns, in the zone it was
  /// added in.
  void Function() onCancel(void Function() listener) {
    final entry = _Listener(Zone.current.bindCallbackGuarded(listener));
    _listeners.add(entry);
    if (isCancelled) scheduleMicrotask(_notify);
    return () => _listeners.remove(entry);
  }

  /// Listeners added with [onCancel] that still wait.
  @visibleForTesting
  int get listenerCount => _listeners.length;

  void cancel() {
    if (_completer.isCompleted) return;
    _completer.complete();
    if (_listeners.isNotEmpty) scheduleMicrotask(_notify);
  }

  void _notify() {
    final listeners = [..._listeners];
    _listeners.clear();
    for (final entry in listeners) {
      entry.run();
    }
  }
}

/// One added listener, so that adding the same function twice gives two
/// listeners that are removed one by one.
class _Listener {
  _Listener(this.run);

  final void Function() run;
}

class CancelledException implements Exception {
  const CancelledException();

  @override
  String toString() => 'Cancelled';
}
