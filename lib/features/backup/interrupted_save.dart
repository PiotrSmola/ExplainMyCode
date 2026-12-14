import 'package:material_ui/material_ui.dart';

import '../../core/documents.dart';
import '../../l10n/strings.dart';

/// Tells the user how an export ended when Android finished it after the app
/// had been closed while the system file picker was open.
Future<void> showInterruptedSave(
  DocumentSaver saver,
  GlobalKey<ScaffoldMessengerState> messenger,
) async {
  final result = await saver.takeInterrupted();
  final state = messenger.currentState;
  if (result == null || state == null || !state.mounted) return;
  final t = Strings.of(state.context);
  if (t == null) return;
  state.showSnackBar(
    SnackBar(
      content: Text(switch (result) {
        SaveResult.saved => t.exportSaved,
        SaveResult.cancelled => t.exportCancelled,
        SaveResult.failed => t.exportFailed,
      }),
    ),
  );
}
