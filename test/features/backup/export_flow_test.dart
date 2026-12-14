import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/documents.dart';
import 'package:explain_my_code/features/backup/application/providers.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_documents.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('export saves own notes through the system picker', (
    tester,
  ) async {
    final db = memoryDatabase();
    final clock = FixedClock(DateTime.utc(2026, 6, 1, 18));
    final saver = FakeDocumentSaver();
    final offline = FakeRepoSource(
      error: const RepoSourceException(RepoErrorKind.network),
    );
    await pumpTestApp(
      tester,
      source: offline,
      db: db,
      clock: clock,
      overrides: [documentSaverProvider.overrideWithValue(saver)],
    );

    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('open-export')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('open-export')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to export yet'), findsOneWidget);
    final button = find.byKey(const ValueKey('export-markdown'));
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    // Study data written elsewhere in the app.
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    final sessions = SessionRepository(db, clock: clock);
    final id = (await sessions.start(repoId: sampleRepoId, size: 2))!;
    final queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.hard);
    await sessions.saveNote(queue[1], 'Check the empty list case');
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('open-export')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('open-export')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('export-json')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    // Let the list settle where it scrolled to before tapping.
    await tester.pumpAndSettle();
    expect(find.text('2 cards, 1 note'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('export-markdown')));
    await tester.pumpAndSettle();
    expect(find.text('File saved.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final file = saver.saved.single;
    expect(file.fileName, 'explainmycode-notes-2026-06-01.md');
    expect(file.mimeType, 'text/markdown');
    expect(file.text, contains('> Check the empty list case'));
    expect(file.text, contains('explainmycode/example'));

    await tester.ensureVisible(find.byKey(const ValueKey('export-refs')));
    await tester.tap(find.byKey(const ValueKey('export-refs')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('export-json')));
    await tester.pumpAndSettle();
    saver.result = SaveResult.cancelled;
    await tester.tap(find.byKey(const ValueKey('export-json')));
    await tester.pumpAndSettle();
    expect(find.text('Saving cancelled.'), findsOneWidget);
    expect(saver.saved.last.fileName, endsWith('.json'));
    expect(saver.saved.last.text, isNot(contains('explainmycode/example')));

    // A failure is reported and the buttons work again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    saver.error = Exception('the picker failed');
    await tester.tap(find.byKey(const ValueKey('export-json')));
    await tester.pumpAndSettle();
    expect(find.text('The file could not be saved.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('export-markdown')))
          .onPressed,
      isNotNull,
    );

    await tearDownApp(tester, db);
  });
}
