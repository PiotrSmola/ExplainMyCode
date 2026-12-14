import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('downloaded files stay available offline after a restart', (
    tester,
  ) async {
    final db = memoryDatabase();
    final source = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 30,
        'README.md': '# Sample\n\nSynthetic text.\n' * 20,
      },
    );
    await pumpTestApp(tester, source: source, db: db);
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'github.com/octo-org/sample.app',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    expect(find.text('Files to study'), findsOneWidget);
    expect(find.text('src/app.py'), findsOneWidget);
    expect(find.textContaining('available offline'), findsNWidgets(2));

    // Restart without network.
    source.error = const RepoSourceException(RepoErrorKind.network);
    await pumpTestApp(tester, source: source, db: db);
    expect(find.text('Your projects'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('project-42')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('src/app.py'));
    await tester.pumpAndSettle();
    expect(find.text('def main():'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Delete the project with its data.
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete project and local data'));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('confirm-delete'));
    expect(
      tester.widget<FilledButton>(confirm).style!.backgroundColor!.resolve({}),
      Theme.of(tester.element(confirm)).colorScheme.error,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Your projects'), findsNothing);
    expect(find.text('sample.app was deleted.'), findsOneWidget);
    final count = await db
        .customSelect('SELECT COUNT(*) AS c FROM sources')
        .getSingle();
    expect(count.read<int>('c'), 0);

    await tearDownApp(tester, db);
  });
}
