import 'dart:io';

import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/interview/application/providers.dart';
import 'package:explain_my_code/features/interview/data/recording_store.dart';
import 'package:explain_my_code/features/interview/ui/recorder_panel.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_audio.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  late Directory base;
  setUp(() => base = Directory.systemTemp.createTempSync('emc-scroll'));
  tearDown(() => base.deleteSync(recursive: true));

  testWidgets('scrolling up to read the code keeps recording', (tester) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    // Code text size 130%, one of the options in the settings.
    await db
        .into(db.preferences)
        .insert(PreferencesCompanion.insert(key: 'code_scale', value: '1.3'));
    final audio = FakeAudioRecorder();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
      overrides: [
        audioRecorderProvider.overrideWithValue(audio),
        recordingStoreProvider.overrideWithValue(
          RecordingStore(db, () async => base),
        ),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('tab-study')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try the built-in example').last);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byKey(const ValueKey('study-project'))))
        .pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-interview')));
    await tester.pumpAndSettle();

    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    final panel = find.byType(RecorderPanel, skipOffstage: false);
    var scrolledAway = false;
    while (!scrolledAway &&
        find.byKey(const ValueKey('reveal')).evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byKey(const ValueKey('start-recording')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-recording')));
      await tester.pump();
      await tester.pump();
      expect(audio.recordingPath, isNotNull);
      // Reveal and read the code from the top while still speaking.
      await tester.tap(find.byKey(const ValueKey('reveal')));
      await tester.pumpAndSettle();
      tester.state<ScrollableState>(vertical.first).position.jumpTo(0);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      scrolledAway = panel.evaluate().isEmpty;
      if (!scrolledAway) {
        await tester.ensureVisible(
          find.byKey(const ValueKey('stop-recording')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('stop-recording')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('grade-good')));
        await tester.pumpAndSettle();
      }
    }
    expect(scrolledAway, isTrue, reason: 'a long card moves the panel away');
    // Providers nobody listens to any more go away with the next frame.
    await tester.pump();
    expect(audio.recordingPath, isNotNull, reason: 'still recording');
    final session = StudySession(await db.select(db.sessions).getSingle());
    final saved = (await db.select(db.recordings).get()).length;

    // Back at the panel, the take goes on and can be stopped as usual.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stop-recording')),
      300,
      scrollable: vertical.first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stop-recording')), findsOneWidget);
    expect(find.text('0:02 / 1:30'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stop-recording')));
    await tester.pumpAndSettle();
    expect(audio.recordingPath, isNull);
    final recordings = await db.select(db.recordings).get();
    expect(recordings, hasLength(saved + 1));
    expect(recordings.last.cardId, session.currentCardId);
    await tearDownApp(tester, db);
  });
}
