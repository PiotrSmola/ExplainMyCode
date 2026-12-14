import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether a button is opening a screen it first has to prepare, such as a
/// new session. Such buttons are disabled meanwhile, so a double tap opens
/// one screen.
final openingProvider = NotifierProvider<Opening, bool>(Opening.new);

class Opening extends Notifier<bool> {
  var _disposed = false;

  @override
  bool build() {
    ref.onDispose(() => _disposed = true);
    return false;
  }

  /// Runs [open] unless another one is running. The lock is held until the
  /// frame after [open], when the new screen covers the buttons.
  Future<void> run(Future<void> Function() open) async {
    if (state) return;
    state = true;
    try {
      await open();
      await WidgetsBinding.instance.endOfFrame;
    } finally {
      if (!_disposed) state = false;
    }
  }
}
