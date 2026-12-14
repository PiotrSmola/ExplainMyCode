import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/documents.dart';
import 'features/backup/interrupted_save.dart';

void main() {
  final messenger = GlobalKey<ScaffoldMessengerState>();
  runApp(
    ProviderScope(child: ExplainMyCodeApp(scaffoldMessengerKey: messenger)),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(showInterruptedSave(const ChannelDocumentSaver(), messenger));
  });
}
