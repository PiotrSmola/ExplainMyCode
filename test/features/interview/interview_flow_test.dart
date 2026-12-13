import 'dart:io';

import 'package:explain_my_code/core/audio.dart';
import 'package:explain_my_code/features/interview/application/providers.dart';
import 'package:explain_my_code/features/interview/data/recording_store.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_audio.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  late Directory base;
  setUp(() => base = Directory.systemTemp.createTempSync('emc-int'));
  tearDown(() => base.deleteSync(recursive: true));

  Future<FakeAudioRecorder> openInterview(WidgetTester tester, db) async {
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
    expect(find.textContaining('Question 1 of'), findsOneWidget);
    return audio;
  }

  testWidgets('record, play and delete an answer', (tester) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    expect(audio.permissionRequests, 0, reason: 'asked only after a tap');

    await tester.tap(find.byKey(const ValueKey('start-recording')));
    await tester.pump();
    await tester.pump();
    expect(audio.permissionRequests, 1);
    expect(find.text('0:00 / 1:30'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:02 / 1:30'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stop-recording')));
    await tester.pumpAndSettle();
    expect(find.text('Recording 1'), findsOneWidget);
    expect(find.text('0:04'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('play-0')));
    await tester.pumpAndSettle();
    expect(audio.playing, endsWith('.m4a'));
    audio.emit(const PlaybackFinished());
    await tester.pumpAndSettle();

    // The limit stops and keeps the recording.
    await tester.tap(find.byKey(const ValueKey('start-recording')));
    await tester.pump();
    await tester.pump();
    File(audio.recordingPath!).writeAsBytesSync([1, 2, 3]);
    audio.emit(const RecordingLimitReached(maxRecording));
    await tester.pumpAndSettle();
    expect(find.text('Recording 2'), findsOneWidget);
    expect(find.textContaining('90 second limit'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('delete-recording-0')));
    await tester.pumpAndSettle();
    expect(find.text('Recording 2'), findsNothing);
    expect(await db.select(db.recordings).get(), hasLength(1));
    await tearDownApp(tester, db);
  });

  testWidgets('a refused permission explains how to continue', (tester) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    audio.grantOnRequest = false;
    await tester.tap(find.byKey(const ValueKey('start-recording')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Microphone access was not granted'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('stop-recording')), findsNothing);
    // The question can still be answered and rated.
    await tester.tap(find.byKey(const ValueKey('reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('grade-good')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Question 2 of'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
