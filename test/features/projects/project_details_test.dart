import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/ui/project_study_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// Facts on the project screen and the folder map of the built-in example.
void main() {
  testWidgets('card counts are facts, not chips', (tester) async {
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    final panel = find.byType(ProjectStudyPanel);
    expect(
      find.descendant(of: panel, matching: find.byType(Chip)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: panel,
        matching: find.textContaining(RegExp(r'^What does it do\? \(\d+\)$')),
      ),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });

  testWidgets('file status is announced once', (tester) async {
    final semantics = tester.ensureSemantics();
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    final status = find.textContaining('available offline').first;
    await tester.ensureVisible(status);
    await tester.pumpAndSettle();
    final node = tester.getSemantics(status);
    expect(
      RegExp('available offline').allMatches(node.label).length,
      1,
      reason: node.label,
    );
    semantics.dispose();
    await tearDownApp(tester, db);
  });

  testWidgets('the folder map counts files to study in a calm colour', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('folder-map')));
    await tester.pumpAndSettle();
    final badge = tester.widget<Badge>(
      find.descendant(
        of: find.byKey(const ValueKey('dir-lib')),
        matching: find.byType(Badge),
      ),
    );
    final scheme = Theme.of(
      tester.element(find.byKey(const ValueKey('dir-lib'))),
    ).colorScheme;
    expect(badge.backgroundColor, scheme.secondaryContainer);
    expect(badge.backgroundColor, isNot(scheme.error));
    expect(find.bySemanticsLabel(RegExp(r'\d+ files? to study')), findsWidgets);
    semantics.dispose();
    await tearDownApp(tester, db);
  });
}
