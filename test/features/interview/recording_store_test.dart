import 'dart:io';

import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/interview/application/providers.dart';
import 'package:explain_my_code/features/interview/data/recording_store.dart';
import 'package:explain_my_code/features/projects/application/providers.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';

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
}
