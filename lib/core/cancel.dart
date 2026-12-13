import 'dart:async';

/// Cooperative cancellation for long operations such as downloads.
class CancelToken {
  final _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) _completer.complete();
  }
}

class CancelledException implements Exception {
  const CancelledException();

  @override
  String toString() => 'Cancelled';
}
