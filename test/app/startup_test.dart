import 'dart:async';

import 'package:explain_my_code/app/app.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('the first frame has the stored theme and language', (
    tester,
  ) async {
    final db = memoryDatabase();
    for (final (key, value) in [('theme', 'dark'), ('locale', 'pl')]) {
      await db
          .into(db.preferences)
          .insert(PreferencesCompanion.insert(key: key, value: value));
    }
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    await tester.runAsync(() => loadSettings(container));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ExplainMyCodeApp(),
      ),
    );
    // No more frames: this is the first one.
    final context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(Localizations.localeOf(context), const Locale('pl'));
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    // Lets the stream queries close before the database does.
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });

  testWidgets('a slow start shows the defaults first', (tester) async {
    final never = StreamController<Map<String, String>>();
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWith((ref) => never.stream)],
    );
    await tester.runAsync(
      () => loadSettings(container, timeout: const Duration(milliseconds: 20)),
    );
    expect(container.read(settingsProvider).themeMode, ThemeMode.system);
    container.dispose();
    await never.close();
  });
}
