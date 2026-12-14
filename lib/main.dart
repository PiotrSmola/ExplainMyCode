import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/documents.dart';
import 'core/error_reporting.dart';
import 'features/backup/interrupted_save.dart';
import 'features/settings/settings.dart';

Future<void> main() async {
  if (kReleaseMode) reportErrorTypesOnly();
  WidgetsFlutterBinding.ensureInitialized();
  // The launch screen stays while the stored theme and language are read,
  // so the first frame does not flash the defaults.
  final container = ProviderContainer();
  await loadSettings(container);
  final messenger = GlobalKey<ScaffoldMessengerState>();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: ExplainMyCodeApp(scaffoldMessengerKey: messenger),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(showInterruptedSave(const ChannelDocumentSaver(), messenger));
  });
}
