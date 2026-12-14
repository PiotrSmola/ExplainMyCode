import 'dart:io';

import 'package:drift/drift.dart';

import '../../../core/clock.dart';
import '../../../core/db/database.dart';
import '../../../core/error_reporting.dart';

/// Below this an answer counts as empty and is not kept.
const minRecording = Duration(milliseconds: 700);

/// Answer recordings: files in private app storage, rows in the database.
class RecordingStore {
  RecordingStore(
    this.db,
    this._baseDir, {
    this.clock = const SystemClock(),
    this.reportError = reportHandledError,
  });

  final AppDatabase db;
  final Future<Directory> Function() _baseDir;
  final Clock clock;

  /// Receives the errors that the store handles itself. By default they are
  /// reported by type only.
  final void Function(String what, Object error) reportError;

  Future<Directory> _dir() async {
    final dir = Directory('${(await _baseDir()).path}/recordings');
    // Small synchronous calls keep the store simple and testable.
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Absolute path for a new recording and its stored relative name.
  Future<(String, String)> newFile() async {
    final name = 'answer-${clock.now().toUtc().microsecondsSinceEpoch}.m4a';
    return ('${(await _dir()).path}/$name', name);
  }

  Future<String> absolutePath(String relPath) async =>
      '${(await _dir()).path}/$relPath';

  /// Keeps a finished recording, or removes the file when it is empty.
  Future<bool> save({
    required String relPath,
    required Duration? duration,
    String? cardId,
    String? sessionId,
  }) async {
    final file = File(await absolutePath(relPath));
    final exists = file.existsSync();
    final size = exists ? file.lengthSync() : 0;
    if (duration == null || duration < minRecording || size == 0) {
      if (exists) file.deleteSync();
      return false;
    }
    await db
        .into(db.recordings)
        .insert(
          RecordingsCompanion.insert(
            cardId: Value(cardId),
            sessionId: Value(sessionId),
            relPath: relPath,
            durationMs: duration.inMilliseconds,
            createdAtUtc: clock.now().toUtc(),
          ),
        );
    return true;
  }

  Future<void> discard(String relPath) async {
    final file = File(await absolutePath(relPath));
    if (file.existsSync()) file.deleteSync();
  }

  Stream<List<Recording>> watchForCard(String cardId) =>
      (db.select(db.recordings)
            ..where((r) => r.cardId.equals(cardId))
            ..orderBy([(r) => OrderingTerm.asc(r.createdAtUtc)]))
          .watch();

  Future<void> delete(Recording recording) async {
    await (db.delete(
      db.recordings,
    )..where((r) => r.id.equals(recording.id))).go();
    await discard(recording.relPath);
  }

  /// Removes files whose rows were already deleted, e.g. with a project.
  ///
  /// Never throws: the rows are gone, so the caller has to finish its work.
  /// A file that cannot be deleted is reported by error type, and the
  /// remaining files are still deleted.
  Future<void> deleteFiles(List<String> relPaths) async {
    for (final p in relPaths) {
      if (p.contains('/') || p.contains('..')) continue;
      try {
        await discard(p);
      } on Object catch (error) {
        reportError('Deleting a recording', error);
      }
    }
  }

  Future<int> deleteAll() async {
    final rows = await db.select(db.recordings).get();
    await db.delete(db.recordings).go();
    final dir = await _dir();
    for (final f in dir.listSync()) {
      if (f is File) f.deleteSync();
    }
    return rows.length;
  }

  Stream<(int, int)> watchUsage() => db
      .select(db.recordings)
      .watch()
      .map((rows) => (rows.length, rows.fold(0, (s, r) => s + r.durationMs)));
}
