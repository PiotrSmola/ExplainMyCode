import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repo_source.dart';
import '../helpers/test_app.dart';

final _offline = FakeRepoSource(
  error: const RepoSourceException(RepoErrorKind.network),
);

Finder _vertical() => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, String key) =>
    _tapFinder(tester, find.byKey(ValueKey(key)));

Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _vertical().last);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _back(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator)).pop();

/// Visits the main screens of the example project and runs [check] on each.
Future<void> _walk(
  WidgetTester tester,
  AppDatabase db,
  Future<void> Function(String screen) check,
) async {
  await pumpTestApp(
    tester,
    source: _offline,
    db: db,
    clock: FixedClock(DateTime(2026, 6, 1, 18)),
  );
  await check('projects (empty)');
  await _tap(tester, 'try-example');
  await check('project');
  await _tap(tester, 'folder-map');
  await check('folder map');
  _back(tester);
  await tester.pumpAndSettle();
  await _tap(tester, 'browse-cards');
  await check('card browser');
  while (find.byType(ListTile).evaluate().isEmpty) {
    await tester.drag(_vertical().last, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  await _tapFinder(tester, find.byType(ListTile).first);
  await check('card preview');
  _back(tester);
  await tester.pumpAndSettle();
  _back(tester);
  await tester.pumpAndSettle();
  await _tap(tester, 'study-project');
  await check('session question');
  await _tap(tester, 'reveal');
  await check('session answer');
  await _tap(tester, 'grade-good');
  await check('session next card');
  await _tap(tester, 'session-menu');
  await check('session menu');
  _back(tester);
  await tester.pumpAndSettle();
  for (var i = 1; i < 5; i++) {
    await _tap(tester, 'reveal');
    await _tap(tester, 'grade-good');
  }
  await check('session summary');
  await _tap(tester, 'finish');
  _back(tester);
  await tester.pumpAndSettle();
  await _tap(tester, 'tab-study');
  await check('study tab');
  await _tap(tester, 'tab-progress');
  await check('progress tab');
  await _tap(tester, 'tab-projects');
  await _tap(tester, 'open-settings');
  await check('settings');
  await _tap(tester, 'open-export');
  await check('export');
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'tap targets, labels and contrast (${dark ? 'dark' : 'light'})',
      (tester) async {
        final db = memoryDatabase();
        if (dark) {
          await db
              .into(db.preferences)
              .insert(PreferencesCompanion.insert(key: 'theme', value: 'dark'));
        }
        final handle = tester.ensureSemantics();
        await _walk(tester, db, (screen) async {
          await expectLater(
            tester,
            meetsGuideline(androidTapTargetGuideline),
            reason: screen,
          );
          await expectLater(
            tester,
            meetsGuideline(labeledTapTargetGuideline),
            reason: screen,
          );
          await expectLater(
            tester,
            meetsGuideline(textContrastGuideline),
            reason: screen,
          );
        });
        handle.dispose();
        await tearDownApp(tester, db);
      },
    );
  }

  testWidgets('the title above the link field is a heading', (tester) async {
    final semantics = tester.ensureSemantics();
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    expect(
      tester.getSemantics(find.text('Add a public repository')),
      isSemantics(label: 'Add a public repository', isHeader: true),
    );
    final field = tester.getSemantics(find.byKey(const ValueKey('repo-link')));
    expect(field.label, isNot(contains('Add a public repository')));
    expect(field.label, isNot(contains('Copy the address')));
    semantics.dispose();
    await tearDownApp(tester, db);
  });

  testWidgets('progress tiles keep words whole with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = memoryDatabase();
    await pumpTestApp(tester, source: FakeRepoSource(), db: db);
    await _tap(tester, 'tab-progress');

    // Each label stays on one line, as high as the shortest one.
    final line = tester.getSize(find.text('New')).height;
    for (final label in ['Rated today', 'Rated in total', 'In review']) {
      expect(tester.getSize(find.text(label)).height, line, reason: label);
    }
    expect(tester.getSize(find.text('Reported')).height, line);
    await tearDownApp(tester, db);
  });

  testWidgets('large text on a narrow phone does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = memoryDatabase();
    // Layout errors fail the test on their own.
    await _walk(tester, db, (_) async {});
    await tearDownApp(tester, db);
  });
}
