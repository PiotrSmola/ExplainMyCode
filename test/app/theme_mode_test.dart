import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repo_source.dart';
import '../helpers/test_app.dart';

/// Brightness of the theme the app currently shows.
Brightness _shown(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Navigator).first)).brightness;

Future<void> _phoneIn(WidgetTester tester, Brightness brightness) async {
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String theme) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const ValueKey('theme')),
      matching: find.text(theme),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the system theme follows the phone, a chosen one does not', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final db = memoryDatabase();
    await _phoneIn(tester, Brightness.light);
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    expect(_shown(tester), Brightness.light);

    await _phoneIn(tester, Brightness.dark);
    expect(_shown(tester), Brightness.dark);

    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await _choose(tester, 'Light');
    expect(_shown(tester), Brightness.light);

    await _phoneIn(tester, Brightness.light);
    await _choose(tester, 'Dark');
    expect(_shown(tester), Brightness.dark);
    await _phoneIn(tester, Brightness.dark);
    await _phoneIn(tester, Brightness.light);
    expect(_shown(tester), Brightness.dark);

    await _choose(tester, 'System');
    expect(_shown(tester), Brightness.light);
    await _phoneIn(tester, Brightness.dark);
    expect(_shown(tester), Brightness.dark);
    await tearDownApp(tester, db);
  });

  testWidgets('the chosen theme is kept after a restart', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final db = memoryDatabase();
    await _phoneIn(tester, Brightness.light);
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await tester.tap(find.byKey(const ValueKey('open-settings')).first);
    await tester.pumpAndSettle();
    await _choose(tester, 'Dark');

    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    expect(_shown(tester), Brightness.dark);
    await tearDownApp(tester, db);
  });
}
