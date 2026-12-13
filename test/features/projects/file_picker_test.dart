import 'package:explain_my_code/app/app.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';

void main() {
  testWidgets('pick suggested files, download and open one', (tester) async {
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n' * 60,
        'docs/guide.md': '# Guide\n\nText\n' * 80,
        'logo.png': 'x',
        'tests/test_app.py': 'def test():\n    pass\n' * 40,
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repoSourceProvider.overrideWithValue(fake)],
        child: const ExplainMyCodeApp(),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'github.com/octo-org/sample.app',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();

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
    expect(find.text('Downloaded files'), findsOneWidget);
    expect(fake.calls.where((c) => c.startsWith('blob')), hasLength(2));
    await tester.tap(find.text('src/app.py'));
    await tester.pumpAndSettle();
    expect(find.text('def main():'), findsWidgets);
  });

  testWidgets('an empty repository explains what happened', (tester) async {
    final fake = FakeRepoSource(metadata: {sampleRepo: sampleMetadata});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repoSourceProvider.overrideWithValue(fake)],
        child: const ExplainMyCodeApp(),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'github.com/octo-org/sample.app',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no commits yet'), findsOneWidget);
  });
}
