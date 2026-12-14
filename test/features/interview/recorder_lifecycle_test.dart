import 'dart:io';

import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/interview/application/providers.dart';
import 'package:explain_my_code/features/interview/data/recording_store.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_audio.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

/// Leaving a card while its answer is recorded turns the microphone off and
/// keeps what was said, as the stop button does.
void main() {
  late Directory base;
  setUp(() => base = Directory.systemTemp.createTempSync('emc-leave'));
  tearDown(() => base.deleteSync(recursive: true));

  Future<FakeAudioRecorder> openInterview(
    WidgetTester tester,
    AppDatabase db,
  ) async {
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

  Future<String> record(WidgetTester tester, FakeAudioRecorder audio) async {
    await tester.ensureVisible(find.byKey(const ValueKey('start-recording')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-recording')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(audio.recordingPath, isNotNull, reason: 'recording started');
    return audio.recordingPath!;
  }

  Future<String> firstCard(AppDatabase db) async =>
      StudySession(await db.select(db.sessions).getSingle()).queue.first;

  Future<void> expectKept(
    WidgetTester tester,
    AppDatabase db,
    FakeAudioRecorder audio,
    String path, {
    required String cardId,
  }) async {
    expect(tester.takeException(), isNull);
    expect(audio.recordingPath, isNull, reason: 'the microphone is off');
    final saved = await db.select(db.recordings).get();
    expect(saved, hasLength(1), reason: 'the answer is kept');
    expect(saved.single.cardId, cardId);
    expect(File(path).existsSync(), isTrue);
  }

  for (final outcome in ['grade-good', 'grade-again', 'skip']) {
    testWidgets('$outcome while recording keeps the answer', (tester) async {
      final db = memoryDatabase();
      final audio = await openInterview(tester, db);
      final cardId = await firstCard(db);
      final path = await record(tester, audio);
      if (outcome != 'skip') {
        await tester.tap(find.byKey(const ValueKey('reveal')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(ValueKey(outcome)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Question 2 of'), findsOneWidget);
      await expectKept(tester, db, audio, path, cardId: cardId);
      // The next question starts without a recording in progress.
      expect(find.byKey(const ValueKey('start-recording')), findsOneWidget);
      expect(find.byKey(const ValueKey('stop-recording')), findsNothing);
      await tearDownApp(tester, db);
    });
  }

  testWidgets('reporting the card while recording keeps the answer', (
    tester,
  ) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    final cardId = await firstCard(db);
    final path = await record(tester, audio);
    await tester.tap(find.byKey(const ValueKey('session-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flag')));
    await tester.pumpAndSettle();
    await expectKept(tester, db, audio, path, cardId: cardId);
    await tearDownApp(tester, db);
  });

  testWidgets('ending the session while recording keeps the answer', (
    tester,
  ) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    final cardId = await firstCard(db);
    final path = await record(tester, audio);
    await tester.tap(find.byKey(const ValueKey('session-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('end-session')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('start-session')), findsOneWidget);
    await expectKept(tester, db, audio, path, cardId: cardId);
    await tearDownApp(tester, db);
  });

  testWidgets('going back while recording keeps the answer', (tester) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    final cardId = await firstCard(db);
    final path = await record(tester, audio);
    // The microphone goes off as soon as the screen starts to close.
    await tester.pageBack();
    await tester.pump();
    expect(audio.recordingPath, isNull);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('resume-session')), findsOneWidget);
    await expectKept(tester, db, audio, path, cardId: cardId);
    await tearDownApp(tester, db);
  });

  testWidgets('a take that is too short is discarded on leaving', (
    tester,
  ) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    final path = await record(tester, audio);
    audio.nextDuration = const Duration(milliseconds: 300);
    await tester.tap(find.byKey(const ValueKey('skip')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(audio.recordingPath, isNull);
    expect(await db.select(db.recordings).get(), isEmpty);
    expect(File(path).existsSync(), isFalse);
    await tearDownApp(tester, db);
  });

  testWidgets('a take started after leaving the card is thrown away', (
    tester,
  ) async {
    final db = memoryDatabase();
    final audio = await openInterview(tester, db);
    // The permission prompt is still open when the card is skipped.
    audio.holdPermission = true;
    await tester.tap(find.byKey(const ValueKey('start-recording')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skip')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Question 2 of'), findsOneWidget);
    audio.releasePermission();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(audio.recordingPath, isNull, reason: 'nothing is recording');
    expect(await db.select(db.recordings).get(), isEmpty);
    expect(
      Directory('${base.path}/recordings').existsSync()
          ? Directory('${base.path}/recordings').listSync()
          : const [],
      isEmpty,
      reason: 'no file is left behind',
    );
    await tearDownApp(tester, db);
  });
}
