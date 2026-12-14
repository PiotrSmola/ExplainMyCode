import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

Future<void> openPicker(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('repo-link')),
    'github.com/octo-org/sample.app',
  );
  await tester.tap(find.byKey(const ValueKey('load')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('choose-files')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pick suggested files, download and open one', (tester) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 60,
        'docs/guide.md': '# Guide\n\nText\n' * 80,
        'logo.png': 'x',
        'tests/test_app.py': 'def test():\n    pass\n' * 40,
      },
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);

    expect(find.text('Suggested'), findsOneWidget);
    expect(find.text('Selected 2 of 3'), findsOneWidget);
    expect(
      find.text('tests'),
      findsNothing,
      reason: 'tests are hidden by default',
    );
    await tester.tap(find.text('Tests'));
    await tester.pumpAndSettle();
    expect(find.text('tests'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    expect(find.text('Files to study'), findsOneWidget);
    expect(fake.calls.where((c) => c.startsWith('blob')), hasLength(2));
    await tester.tap(find.text('src/app.py'));
    await tester.pumpAndSettle();
    expect(find.text('def main():'), findsWidgets);
    await tearDownApp(tester, db);
  });

  testWidgets('a link to a file on the default branch selects that file', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 60,
        'src/util.py': 'def helper():\n    return 2\n' * 40,
        'docs/guide.md': '# Guide\n\nText\n' * 80,
        '.env': 'TOKEN=x\n',
      },
    );
    await pumpTestApp(tester, source: fake, db: db);

    Future<void> choose(String link) async {
      await tester.enterText(find.byKey(const ValueKey('repo-link')), link);
      await tester.tap(find.byKey(const ValueKey('load')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-files')));
      await tester.pumpAndSettle();
    }

    Future<void> backToForm() async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    bool checked(String path) => tester
        .widget<CheckboxListTile>(find.byKey(ValueKey('file-$path')))
        .value!;

    const blob = 'https://github.com/octo-org/sample.app/blob';
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      '$blob/main/src/util.py#L3',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'The link points to src/util.py. '
        'This file is selected when you choose files.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('subpage'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await choose('$blob/main/src/util.py#L3');
    expect(find.text('Selected 1 of 3'), findsOneWidget);
    expect(checked('src/util.py'), isTrue);
    expect(checked('src/app.py'), isFalse);
    await backToForm();

    // Another branch keeps the notice and the suggestions.
    await choose('$blob/develop/src/util.py');
    expect(find.text('Selected 3 of 3'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('subpage'), findsOneWidget);
    expect(find.textContaining('src/util.py'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // A file the list never offers is not selected either.
    await choose('$blob/main/.env');
    expect(find.text('Selected 3 of 3'), findsOneWidget);
    await backToForm();
    await tearDownApp(tester, db);
  });

  testWidgets('a linked file that cannot be studied is not selected', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 60,
        // 300 000 bytes, over the limit for a file to study.
        'src/big.py': 'value = 1\n' * 30000,
      },
    );
    await pumpTestApp(tester, source: fake, db: db);
    const blob = 'https://github.com/octo-org/sample.app/blob';
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      '$blob/main/src/big.py',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();

    CheckboxListTile tile(String path) =>
        tester.widget<CheckboxListTile>(find.byKey(ValueKey('file-$path')));
    expect(tile('src/big.py').value, isFalse);
    expect(tile('src/app.py').value, isTrue);
    expect(find.textContaining('src/big.py cannot be studied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // A file gone from the default branch is explained as well.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      '$blob/main/src/gone.py',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'src/gone.py is not in the latest version of the default branch.',
      ),
      findsOneWidget,
    );
    expect(tile('src/app.py').value, isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tearDownApp(tester, db);
  });

  testWidgets('an empty repository explains what happened', (tester) async {
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(metadata: {sampleRepo: sampleMetadata}),
      db: db,
    );
    await openPicker(tester);
    expect(find.textContaining('no commits yet'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
