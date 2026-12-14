import 'package:explain_my_code/app/app.dart';
import 'package:explain_my_code/core/documents.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/backup/interrupted_save.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_documents.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('explain_my_code/platform');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call)? reply) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          reply == null
              ? null
              : (call) async {
                  calls.add(call);
                  return reply(call);
                },
        );
  }

  setUp(calls.clear);
  tearDown(() => answer(null));

  test('the outcome of a save finished by Android is read once', () async {
    const saver = ChannelDocumentSaver();
    answer((_) => 'saved');
    expect(await saver.takeInterrupted(), SaveResult.saved);
    answer((_) => 'failed');
    expect(await saver.takeInterrupted(), SaveResult.failed);
    answer((_) => null);
    expect(await saver.takeInterrupted(), isNull);
    answer((_) => throw PlatformException(code: 'error'));
    expect(await saver.takeInterrupted(), isNull);
    expect(calls.map((c) => c.method).toSet(), {'takeInterruptedSave'});
    answer(null);
    expect(await saver.takeInterrupted(), isNull);
  });

  test('saving keeps its channel contract', () async {
    const saver = ChannelDocumentSaver();
    Future<SaveResult> save() =>
        saver.save(fileName: 'notes.md', mimeType: 'text/markdown', text: 'x');
    answer((_) => true);
    expect(await save(), SaveResult.saved);
    expect(calls.single.method, 'saveDocument');
    expect(calls.single.arguments, {
      'name': 'notes.md',
      'mime': 'text/markdown',
      'text': 'x',
    });
    answer((_) => false);
    expect(await save(), SaveResult.cancelled);
    answer((_) => throw PlatformException(code: 'write_failed'));
    expect(await save(), SaveResult.failed);
  });

  testWidgets('an export finished after a restart is reported at start', (
    tester,
  ) async {
    final db = memoryDatabase();
    final messenger = GlobalKey<ScaffoldMessengerState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repoSourceProvider.overrideWithValue(
            FakeRepoSource(
              error: const RepoSourceException(RepoErrorKind.network),
            ),
          ),
          databaseProvider.overrideWithValue(db),
        ],
        child: ExplainMyCodeApp(scaffoldMessengerKey: messenger),
      ),
    );
    await tester.pumpAndSettle();

    final saver = FakeDocumentSaver()..interrupted = SaveResult.failed;
    await showInterruptedSave(saver, messenger);
    await tester.pump();
    expect(find.text('The file could not be saved.'), findsOneWidget);

    // Reported only once.
    messenger.currentState!.removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await showInterruptedSave(saver, messenger);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    await tearDownApp(tester, db);
  });
}
