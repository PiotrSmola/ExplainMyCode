import 'dart:io';

import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/error_reporting.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/demo/sample_project.dart'
    show installSampleProject, sampleRepoId;
import 'package:explain_my_code/features/interview/application/providers.dart';
import 'package:explain_my_code/features/interview/data/recording_store.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/projects/ui/project_screen.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import '../projects/file_picker_test.dart' show openPicker;

void main() {
  late AppDatabase db;
  late Directory base;
  late RecordingStore store;

  setUp(() {
    db = memoryDatabase();
    base = Directory.systemTemp.createTempSync('emc-rec');
    store = RecordingStore(db, () async => base);
  });
  tearDown(() async {
    await db.close();
    base.deleteSync(recursive: true);
  });

  Future<String> write(int bytes) async {
    final (path, rel) = await store.newFile();
    File(path).writeAsBytesSync(List.filled(bytes, 7));
    return rel;
  }

  test('keeps real answers and drops empty ones', () async {
    final good = await write(100);
    expect(
      await store.save(
        relPath: good,
        duration: const Duration(seconds: 3),
        cardId: 'c1',
      ),
      isTrue,
    );
    final short = await write(100);
    expect(
      await store.save(
        relPath: short,
        duration: const Duration(milliseconds: 200),
        cardId: 'c1',
      ),
      isFalse,
    );
    final empty = await write(0);
    expect(
      await store.save(relPath: empty, duration: const Duration(seconds: 5)),
      isFalse,
    );
    expect(File(await store.absolutePath(short)).existsSync(), isFalse);
    expect(File(await store.absolutePath(empty)).existsSync(), isFalse);

    final rows = await store.watchForCard('c1').first;
    expect(rows, hasLength(1));
    await store.delete(rows.single);
    expect(File(await store.absolutePath(good)).existsSync(), isFalse);
    expect(await store.watchForCard('c1').first, isEmpty);
  });

  test('deleting files ignores paths outside the folder', () async {
    final outside = File('${base.path}/keep.txt')..writeAsStringSync('x');
    final rel = await write(10);
    await store.deleteFiles(['../keep.txt', rel]);
    expect(outside.existsSync(), isTrue);
    expect(File(await store.absolutePath(rel)).existsSync(), isFalse);
  });

  test('delete all removes rows and files', () async {
    for (var i = 0; i < 3; i++) {
      final rel = await write(50);
      await store.save(
        relPath: rel,
        duration: const Duration(seconds: 2),
        cardId: 'c$i',
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect((await store.watchUsage().first).$1, 3);
    expect(await store.deleteAll(), 3);
    expect((await store.watchUsage().first).$1, 0);
    expect(Directory('${base.path}/recordings').listSync(), isEmpty);
  });

  /// Records an answer for a card of the sample project and returns the
  /// card's path with the recording's file.
  Future<(String, File)> recordForSampleCard(LibraryRepository library) async {
    final cards = CardRepository(db, library);
    await installSampleProject(library, cards);
    final card = (await cards.watchProjectCards(sampleRepoId).first).first;
    final rel = await write(500);
    expect(
      await store.save(
        relPath: rel,
        duration: const Duration(seconds: 5),
        cardId: card.cardId,
      ),
      isTrue,
    );
    return (card.path, File(await store.absolutePath(rel)));
  }

  test('removing a studied file deletes its recordings', () async {
    final library = LibraryRepository(db, deleteRecordings: store.deleteFiles);
    final (path, file) = await recordForSampleCard(library);
    expect(file.existsSync(), isTrue);

    await library.removeStudyFile(sampleRepoId, path);

    expect(await db.select(db.recordings).get(), isEmpty);
    expect(file.existsSync(), isFalse);
  });

  test('the app library deletes recordings with a studied file', () async {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        recordingStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    final library = container.read(libraryProvider);
    final (path, file) = await recordForSampleCard(library);

    await library.removeStudyFile(sampleRepoId, path);

    expect(file.existsSync(), isFalse);
  });

  group('a recording that cannot be deleted', () {
    late List<String> reports;

    setUp(() {
      reports = [];
      store = RecordingStore(
        db,
        () async => base,
        reportError: (what, error) =>
            reportHandledError(what, error, log: reports.add),
      );
    });

    /// Writes a recording file with a fixed name.
    Future<String> named(String name) async {
      File(await store.absolutePath(name)).writeAsBytesSync([1, 2, 3]);
      return name;
    }

    test('does not stop the other files from being deleted', () async {
      final first = await named('answer-1.m4a');
      final stuck = await named('answer-2.m4a');
      final last = await named('answer-3.m4a');

      await IOOverrides.runWithIOOverrides(
        () => store.deleteFiles([first, stuck, last]),
        _StuckFiles({stuck}),
      );

      expect(File(await store.absolutePath(first)).existsSync(), isFalse);
      expect(File(await store.absolutePath(stuck)).existsSync(), isTrue);
      expect(File(await store.absolutePath(last)).existsSync(), isFalse);
      // Only the type is reported, never the file.
      expect(reports, ['Deleting a recording failed: PathAccessException']);
    });

    test('does not stop a studied file from being removed', () async {
      final library = LibraryRepository(
        db,
        deleteRecordings: store.deleteFiles,
      );
      final (path, file) = await recordForSampleCard(library);
      final card = (await db.select(db.recordings).getSingle()).cardId;
      final other = await named('answer-other.m4a');
      await store.save(
        relPath: other,
        duration: const Duration(seconds: 5),
        cardId: card,
      );
      final otherFile = File(await store.absolutePath(other));

      await IOOverrides.runWithIOOverrides(
        () => library.removeStudyFile(sampleRepoId, path),
        _StuckFiles({file.uri.pathSegments.last}),
      );

      expect(await db.select(db.recordings).get(), isEmpty);
      final studied = [
        for (final f in await db.select(db.studyFiles).get()) f.path,
      ];
      expect(studied, isNot(contains(path)));
      expect(otherFile.existsSync(), isFalse);
      expect(reports, ['Deleting a recording failed: PathAccessException']);
    });

    testWidgets('does not keep a deleted project open', (tester) async {
      final appDb = memoryDatabase();
      final appStore = RecordingStore(
        appDb,
        () async => base,
        reportError: (what, error) =>
            reportHandledError(what, error, log: reports.add),
      );
      await pumpTestApp(
        tester,
        source: FakeRepoSource(
          metadata: {sampleRepo: sampleMetadata},
          files: {'app.py': pythonSample, 'README.md': markdownSample},
        ),
        db: appDb,
        overrides: [recordingStoreProvider.overrideWithValue(appStore)],
      );
      await openPicker(tester);
      await tester.tap(find.byKey(const ValueKey('download')));
      await tester.pumpAndSettle();
      final card = (await appDb.select(appDb.cards).get()).first;
      for (final name in ['answer-1.m4a', 'answer-2.m4a']) {
        await appStore.save(
          relPath: await named(name),
          duration: const Duration(seconds: 5),
          cardId: card.cardId,
        );
      }

      // The project is deleted where the first recording cannot be.
      await IOOverrides.runWithIOOverrides(() async {
        await tester.tap(find.byKey(const ValueKey('project-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete project and local data'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('confirm-delete')));
        await tester.pumpAndSettle();
      }, _StuckFiles({'answer-1.m4a'}));

      expect(find.byType(ProjectScreen), findsNothing);
      expect(find.text('sample.app was deleted.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(await appDb.select(appDb.recordings).get(), isEmpty);
      expect(
        File(await store.absolutePath('answer-2.m4a')).existsSync(),
        isFalse,
      );
      expect(reports, ['Deleting a recording failed: PathAccessException']);
      await tearDownApp(tester, appDb);
    });
  });
}

/// Makes the recordings named in [stuck] impossible to delete, like files
/// that the system refuses to remove.
final class _StuckFiles extends IOOverrides {
  _StuckFiles(this.stuck);

  final Set<String> stuck;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return stuck.contains(file.uri.pathSegments.last) ? _StuckFile(file) : file;
  }
}

class _StuckFile implements File {
  _StuckFile(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  bool existsSync() => _file.existsSync();

  @override
  void deleteSync({bool recursive = false}) => throw PathAccessException(
    path,
    const OSError('Permission denied', 13),
    'Cannot delete file',
  );

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
