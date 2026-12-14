import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/documents.dart';
import 'core/error_reporting.dart';
import 'features/backup/interrupted_save.dart';

void main() {
  if (kReleaseMode) reportErrorTypesOnly();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  runApp(
    ProviderScope(child: ExplainMyCodeApp(scaffoldMessengerKey: messenger)),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(showInterruptedSave(const ChannelDocumentSaver(), messenger));
  });
}
