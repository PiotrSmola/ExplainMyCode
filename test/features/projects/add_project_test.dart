import 'dart:async';

import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

Future<FakeRepoSource> pumpApp(
  WidgetTester tester, {
  FakeRepoSource? source,
}) async {
  final db = memoryDatabase();
  addTearDown(() => tearDownApp(tester, db));
  final fake = source ?? FakeRepoSource(metadata: {sampleRepo: sampleMetadata});
  await pumpTestApp(tester, source: fake, db: db);
  return fake;
}

/// Counts metadata requests and holds them until [gate] completes.
class GatedSource extends FakeRepoSource {
  GatedSource() : super(metadata: {sampleRepo: sampleMetadata});

  Completer<void>? gate;
  var requests = 0;

  @override
  Future<RepoMetadata> metadata(RepoRef ref, {CancelToken? cancel}) async {
    requests++;
    await gate?.future;
    return super.metadata(ref, cancel: cancel);
  }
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

  testWidgets('a retry shows progress and sends a single request', (
    tester,
  ) async {
    final source = GatedSource()
      ..error = const RepoSourceException(RepoErrorKind.server);
    await pumpApp(tester, source: source);
    await tester.enterText(
      find.byKey(const ValueKey('repo-link')),
      'github.com/octo-org/sample.app',
    );
    await tester.tap(find.byKey(const ValueKey('load')));
    await tester.pumpAndSettle();
    expect(find.textContaining('server error'), findsOneWidget);
    expect(source.requests, 1);

    source
      ..error = null
      ..gate = Completer<void>();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final retry = find.ancestor(
      of: find.text('Try again'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(retry).onPressed, isNull);
    await tester.tap(find.text('Try again'), warnIfMissed: false);
    await tester.tap(find.text('Try again'), warnIfMissed: false);
    await tester.pump();
    expect(source.requests, 2);

    source.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('sample.app'), findsOneWidget);
    expect(source.requests, 2);
  });
}
