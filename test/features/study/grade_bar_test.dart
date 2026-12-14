import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// The grade buttons under a revealed card, and the summary after them.
void main() {
  late AppDatabase db;

  Future<void> openSession(WidgetTester tester, {String? theme}) async {
    db = memoryDatabase();
    if (theme != null) {
      await db
          .into(db.preferences)
          .insert(PreferencesCompanion.insert(key: 'theme', value: theme));
    }
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      clock: FixedClock(DateTime(2026, 6, 1, 18)),
    );
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    for (final key in ['study-try-example', 'study-project']) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> reveal(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
  }

  Iterable<RenderParagraph> paragraphsOf(WidgetTester tester, String key) =>
      tester
          .renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(RichText),
            ),
          )
          .cast<RenderParagraph>();

  for (final theme in ['light', 'dark']) {
    testWidgets('the hint on the filled button is readable ($theme)', (
      tester,
    ) async {
      await openSession(tester, theme: theme);
      await reveal(tester);
      final [label, hint] = paragraphsOf(tester, 'grade-good').toList();
      expect(label.text.toPlainText(), 'Know it');
      expect(hint.text.toPlainText(), 'in 3 days');
      final color = hint.text.style!.color!;
      expect(color, label.text.style!.color);
      final primary = Theme.of(
        tester.element(find.byKey(const ValueKey('grade-good'))),
      ).colorScheme.primary;
      double luminance(Color c) => c.computeLuminance();
      final (light, dark) = luminance(color) > luminance(primary)
          ? (luminance(color), luminance(primary))
          : (luminance(primary), luminance(color));
      expect((light + 0.05) / (dark + 0.05), greaterThanOrEqualTo(4.5));
      await tearDownApp(tester, db);
    });
  }

  for (final (size, scale) in [
    (const Size(393, 852), 2.0),
    (const Size(344, 882), 1.5),
  ]) {
    testWidgets('large text fits the grade buttons '
        '(${size.width.toInt()} dp, ${scale}x)', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSession(tester);
      await reveal(tester);
      expect(tester.takeException(), isNull);
      for (final grade in ['again', 'hard', 'good', 'easy']) {
        final key = 'grade-$grade';
        final button = tester.getSize(find.byKey(ValueKey(key)));
        expect(button.width, greaterThanOrEqualTo(48));
        expect(button.height, greaterThanOrEqualTo(48));
        for (final paragraph in paragraphsOf(tester, key)) {
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '"${paragraph.text.toPlainText()}" is cut off',
          );
          expect(
            paragraph.size.width,
            lessThanOrEqualTo(button.width),
            reason: '"${paragraph.text.toPlainText()}" is wider than $key',
          );
        }
      }
      // Two rows of two: "Again" and "Hard" above the others.
      final again = tester.getTopLeft(
        find.byKey(const ValueKey('grade-again')),
      );
      final good = tester.getTopLeft(find.byKey(const ValueKey('grade-good')));
      expect(good.dy, greaterThan(again.dy));
      await tearDownApp(tester, db);
    });
  }

  testWidgets('normal text keeps the four buttons in a row', (tester) async {
    await openSession(tester);
    await reveal(tester);
    final again = tester.getTopLeft(find.byKey(const ValueKey('grade-again')));
    final easy = tester.getTopLeft(find.byKey(const ValueKey('grade-easy')));
    expect(easy.dy, again.dy);
    await tearDownApp(tester, db);
  });

  testWidgets('the next review shows a time only when it has one', (
    tester,
  ) async {
    await openSession(tester);
    while (find.text('Session complete').evaluate().isEmpty) {
      await reveal(tester);
      await tester.tap(find.byKey(const ValueKey('grade-good')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Next review: Jun 4, 2026'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('a card rated again shows the time of its next review', (
    tester,
  ) async {
    await openSession(tester);
    while (find.text('Session complete').evaluate().isEmpty) {
      await reveal(tester);
      await tester.tap(find.byKey(const ValueKey('grade-again')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Next review: Jun 1, 2026 18:10'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
