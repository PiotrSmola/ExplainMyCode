import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/ui/card_view.dart';
import 'package:explain_my_code/l10n/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('hidden text is absent from widgets, selection and semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final db = memoryDatabase();
    late LoadedCard card;
    await tester.runAsync(() async {
      final library = LibraryRepository(
        db,
        clock: FixedClock(DateTime.utc(2026)),
      );
      await library.saveSnapshot(
        metadata: sampleMetadata,
        head: const RepoHead(commitSha: 'c1', treeSha: 't1'),
        entries: [
          TreeEntry(
            path: 'app.py',
            type: TreeEntryType.blob,
            mode: '100644',
            sha: 'b1',
            size: 1,
          ),
        ],
        complete: true,
      );
      await library.saveSources(42, [
        const DownloadedSource('app.py', 'b1', pythonSample),
      ]);
      await library.activate(42, 'c1');
      final repo = CardRepository(db, library);
      await repo.syncProject(42);
      final all = await repo.watchProjectCards(42).first;
      card = (await repo.load(
        all.firstWhere((c) => c.kind == 'recall').cardId,
      ))!;
    });
    final hidden = card.lines[card.payload.masked.single - 1].trim();

    Future<void> show({required bool revealed}) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CardView(card: card, revealed: revealed),
            ),
          ),
        ),
      ),
    );

    await show(revealed: false);
    await tester.pumpAndSettle();
    expect(find.textContaining(hidden), findsNothing);
    expect(find.textContaining(hiddenMark), findsOneWidget);
    expect(find.bySemanticsLabel('hidden line'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(hidden))), findsNothing);
    expect(find.text('Which line is missing?'), findsOneWidget);

    await show(revealed: true);
    await tester.pumpAndSettle();
    expect(find.textContaining(hidden), findsOneWidget);
    expect(find.text('Open this version on GitHub'), findsOneWidget);

    var opened = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('explain_my_code/platform'),
      (call) async {
        opened = (call.arguments as Map)['url'] as String;
        return true;
      },
    );
    await tester.tap(find.text('Open this version on GitHub'));
    await tester.pumpAndSettle();
    expect(
      opened,
      startsWith('https://github.com/octo-org/sample.app/blob/c1/app.py#L'),
    );

    semantics.dispose();
    await tearDownApp(tester, db);
  });
}
