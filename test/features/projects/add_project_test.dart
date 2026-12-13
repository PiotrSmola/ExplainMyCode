import 'package:explain_my_code/app/app.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';

Future<FakeRepoSource> pumpApp(
  WidgetTester tester, {
  FakeRepoSource? source,
}) async {
  final fake = source ?? FakeRepoSource(metadata: {sampleRepo: sampleMetadata});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [repoSourceProvider.overrideWithValue(fake)],
      child: const ExplainMyCodeApp(),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('a valid link opens the metadata card', (tester) async {
    final fake = await pumpApp(tester);
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'https://github.com/octo-org/sample.app.git/',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    expect(find.text('sample.app'), findsOneWidget);
    expect(find.text('Default branch: main'), findsOneWidget);
    expect(find.text('License: MIT License'), findsOneWidget);
    expect(fake.calls, ['metadata octo-org/sample.app']);
  });

  testWidgets('a foreign host is rejected without a request', (tester) async {
    final fake = await pumpApp(tester);
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'https://gitlab.com/octo-org/sample.app',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    expect(find.textContaining('not a github.com address'), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('paste reads the clipboard only on tap', (tester) async {
    String? served = 'https://github.com/octo-org/sample.app/tree/dev/src';
    var reads = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return served == null ? null : {'text': served};
        }
        return null;
      },
    );
    await pumpApp(tester);
    expect(reads, 0);
    await tester.tap(find.byKey(const ValueKey('paste')));
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.textContaining('points to a subpage'), findsOneWidget);
    expect(find.text('sample.app'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    served = null;
    await tester.tap(find.byKey(const ValueKey('paste')));
    await tester.pumpAndSettle();
    expect(find.text('The clipboard does not contain text.'), findsOneWidget);
  });

  testWidgets('a missing repository shows an error with retry', (tester) async {
    final fake = await pumpApp(tester, source: FakeRepoSource());
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'github.com/a/b',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    expect(
      find.text('No public repository was found at this address.'),
      findsOneWidget,
    );
    fake.error = const RepoSourceException(RepoErrorKind.network);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
  });
}
