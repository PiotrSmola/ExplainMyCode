import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:explain_my_code/app/app.dart';
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repo_source.dart';

AppDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

/// Pumps the whole app with a fake network and an in-memory database.
Future<void> pumpTestApp(
  WidgetTester tester, {
  required FakeRepoSource source,
  required AppDatabase db,
  Clock? clock,
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        repoSourceProvider.overrideWithValue(source),
        databaseProvider.overrideWithValue(db),
        if (clock != null) clockProvider.overrideWithValue(clock),
        ...overrides,
      ],
      child: const ExplainMyCodeApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Disposes the widget tree before closing the database so that stream
/// queries do not leave pending timers.
Future<void> tearDownApp(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  // Closing inside the fake async zone would wait forever.
  await tester.runAsync(db.close);
}
