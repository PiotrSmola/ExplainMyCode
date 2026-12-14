import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/clock.dart';
import '../../../core/db/database.dart';
import '../domain/repo_models.dart';

/// Summary row for the project list.
class ProjectSummary {
  const ProjectSummary({
    required this.repository,
    required this.fileCount,
    required this.cardCount,
    required this.dueCount,
  });

  final Repository repository;
  final int fileCount;
  final int cardCount;
  final int dueCount;
}

/// A studied path resolved against the active snapshot.
class StudyFileView {
  const StudyFileView({
    required this.path,
    required this.blobSha,
    required this.available,
    required this.pinned,
    this.setAside = false,
    this.size,
    this.languageOverride,
  });

  final String path;

  /// Null when the path no longer exists in the active version.
  final String? blobSha;

  /// Text is stored locally and can be studied offline.
  final bool available;
  final bool pinned;

  /// The active version of the file cannot be studied (too large, empty or
  /// not text), so its cards were left out when the project was updated.
  final bool setAside;
  final int? size;
  final String? languageOverride;
}

class DownloadedSource {
  const DownloadedSource(this.path, this.blobSha, this.text);

  final String path;
  final String blobSha;
  final String text;
}

/// Local library of repositories, versions and downloaded text.
class LibraryRepository {
  LibraryRepository(
    this.db, {
    this.clock = const SystemClock(),
    this.deleteRecordings,
  });

  final AppDatabase db;
  final Clock clock;

  /// Removes recording files, given by relative path, once their rows are
  /// deleted.
  final Future<void> Function(List<String> relPaths)? deleteRecordings;

  DateTime get _now => clock.now().toUtc();

  /// Projects with their counts. Cards count as due when they are due at
  /// [at], which defaults to now; the query does not move on with the clock.
  Stream<List<ProjectSummary>> watchProjects({DateTime? at}) {
    final now = Variable<DateTime>(at?.toUtc() ?? _now);
    return db
        .customSelect(
          'SELECT r.*, '
          '(SELECT COUNT(*) FROM study_files f WHERE f.repo_id = r.repo_id) AS file_count, '
          "(SELECT COUNT(*) FROM cards c WHERE c.repo_id = r.repo_id AND c.status IN ('new','active')) AS card_count, "
          "(SELECT COUNT(*) FROM cards c WHERE c.repo_id = r.repo_id AND c.status = 'active' AND c.due_utc <= ?) AS due_count "
          'FROM repositories r ORDER BY r.updated_at_utc DESC',
          variables: [now],
          readsFrom: {db.repositories, db.studyFiles, db.cards},
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              ProjectSummary(
                repository: db.repositories.map(row.data),
                fileCount: row.read<int>('file_count'),
                cardCount: row.read<int>('card_count'),
                dueCount: row.read<int>('due_count'),
              ),
          ],
        );
  }

  Stream<Repository?> watchRepository(int repoId) => (db.select(
    db.repositories,
  )..where((r) => r.repoId.equals(repoId))).watchSingleOrNull();

  Future<Repository?> repository(int repoId) => (db.select(
    db.repositories,
  )..where((r) => r.repoId.equals(repoId))).getSingleOrNull();

  Future<Snapshot?> snapshot(int repoId, String commitSha) =>
      (db.select(db.snapshots)..where(
            (s) => s.repoId.equals(repoId) & s.commitSha.equals(commitSha),
          ))
          .getSingleOrNull();

  /// Stored versions of a project, newest first.
  Future<List<Snapshot>> snapshots(int repoId) =>
      (db.select(db.snapshots)
            ..where((s) => s.repoId.equals(repoId))
            ..orderBy([(s) => OrderingTerm.desc(s.fetchedAtUtc)]))
          .get();

  /// Stores repository metadata and the listed tree of one commit without
  /// changing the active version.
  Future<void> saveSnapshot({
    required RepoMetadata metadata,
    required RepoHead head,
    required List<TreeEntry> entries,
    required bool complete,
    bool builtIn = false,
  }) {
    final now = _now;
    return db.transaction(() async {
      await db
          .into(db.repositories)
          .insert(
            RepositoriesCompanion.insert(
              repoId: Value(metadata.id),
              owner: metadata.owner,
              name: metadata.name,
              defaultBranch: metadata.defaultBranch,
              description: Value(metadata.description),
              licenseSpdx: Value(metadata.licenseSpdx),
              licenseName: Value(metadata.licenseName),
              language: Value(metadata.language),
              archived: Value(metadata.archived),
              fork: Value(metadata.fork),
              builtIn: Value(builtIn),
              addedAtUtc: now,
              updatedAtUtc: now,
            ),
            onConflict: DoUpdate(
              (old) => RepositoriesCompanion(
                owner: Value(metadata.owner),
                name: Value(metadata.name),
                defaultBranch: Value(metadata.defaultBranch),
                description: Value(metadata.description),
                licenseSpdx: Value(metadata.licenseSpdx),
                licenseName: Value(metadata.licenseName),
                language: Value(metadata.language),
                archived: Value(metadata.archived),
                fork: Value(metadata.fork),
                updatedAtUtc: Value(now),
              ),
            ),
          );
      // A stored version keeps its commit details and the time it was first
      // stored, which orders the versions: "Add files" saves it again with a
      // head that has only the commit and tree SHA. Entries are only ever
      // added, so a complete listing stays complete.
      await db
          .into(db.snapshots)
          .insert(
            SnapshotsCompanion.insert(
              repoId: metadata.id,
              commitSha: head.commitSha,
              treeSha: head.treeSha,
              message: Value(head.message),
              committedAtUtc: Value(head.committedAt?.toUtc()),
              fetchedAtUtc: now,
              completeScope: complete,
            ),
            onConflict: DoUpdate(
              (old) => SnapshotsCompanion(
                treeSha: Value(head.treeSha),
                message: Value.absentIfNull(head.message),
                committedAtUtc: Value.absentIfNull(head.committedAt?.toUtc()),
                completeScope: complete
                    ? const Value(true)
                    : const Value.absent(),
              ),
            ),
          );
      await db.batch((batch) {
        batch.insertAllOnConflictUpdate(db.entries, [
          for (final e in entries)
            if (e.type != TreeEntryType.tree)
              EntriesCompanion.insert(
                repoId: metadata.id,
                commitSha: head.commitSha,
                path: e.path,
                type: e.type.name,
                mode: e.mode,
                size: Value(e.size),
                blobSha: e.sha,
              ),
        ]);
      });
    });
  }

  /// Stores downloaded text and marks the paths as studied.
  Future<void> saveSources(int repoId, List<DownloadedSource> sources) {
    final now = _now;
    return db.transaction(() async {
      for (final s in sources) {
        await db
            .into(db.sources)
            .insertOnConflictUpdate(
              SourcesCompanion.insert(
                repoId: repoId,
                blobSha: s.blobSha,
                content: s.text,
                sizeBytes: utf8.encode(s.text).length,
                fetchedAtUtc: now,
                lastAccessUtc: now,
              ),
            );
        await db
            .into(db.studyFiles)
            .insert(
              StudyFilesCompanion.insert(
                repoId: repoId,
                path: s.path,
                addedAtUtc: now,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    });
  }

  /// Stores text without adding the path to study, e.g. a pubspec.yaml
  /// needed to resolve imports.
  Future<void> cacheSource(int repoId, String blobSha, String text) {
    final now = _now;
    return db
        .into(db.sources)
        .insertOnConflictUpdate(
          SourcesCompanion.insert(
            repoId: repoId,
            blobSha: blobSha,
            content: text,
            sizeBytes: utf8.encode(text).length,
            fetchedAtUtc: now,
            lastAccessUtc: now,
          ),
        );
  }

  /// Makes [commitSha] the version used for study.
  ///
  /// Cards of the [setAside] paths are archived in the same transaction:
  /// their stored text belongs to an older version, so they must not be
  /// studied with this one. The paths stay in the study list, and a later
  /// version that can be studied again brings the unchanged cards back.
  Future<void> activate(
    int repoId,
    String commitSha, {
    Set<String> setAside = const {},
  }) => db.transaction(() async {
    if (setAside.isNotEmpty) {
      await (db.update(db.cards)..where(
            (c) =>
                c.repoId.equals(repoId) &
                c.path.isIn(setAside) &
                c.status.isNotIn(['archived']),
          ))
          .write(const CardsCompanion(status: Value('archived')));
    }
    await (db.update(
      db.repositories,
    )..where((r) => r.repoId.equals(repoId))).write(
      RepositoriesCompanion(
        activeCommit: Value(commitSha),
        updatedAtUtc: Value(_now),
      ),
    );
  });

  /// Deletes stored versions of a project with their file lists, except the
  /// active version and [keep]. Downloaded text stays: versions share it,
  /// and the offline data limit trims it.
  Future<void> pruneVersions(
    int repoId, {
    Set<String> keep = const {},
  }) => db.transaction(() async {
    final active = (await repository(repoId))?.activeCommit;
    final kept = {...keep, if (active != null) active};
    await (db.delete(
      db.entries,
    )..where((e) => e.repoId.equals(repoId) & e.commitSha.isNotIn(kept))).go();
    await (db.delete(
      db.snapshots,
    )..where((s) => s.repoId.equals(repoId) & s.commitSha.isNotIn(kept))).go();
  });

  Stream<List<StudyFileView>> watchStudyFiles(int repoId) {
    return db
        .customSelect(
          'SELECT f.path, f.pinned, f.language_override, e.blob_sha, e.size, '
          '(s.blob_sha IS NOT NULL) AS available, '
          // An update archives every card of a file it cannot store.
          '(EXISTS (SELECT 1 FROM cards c '
          '  WHERE c.repo_id = f.repo_id AND c.path = f.path) '
          ' AND NOT EXISTS (SELECT 1 FROM cards c '
          '  WHERE c.repo_id = f.repo_id AND c.path = f.path '
          "    AND c.status <> 'archived')) AS set_aside "
          'FROM study_files f '
          'JOIN repositories r ON r.repo_id = f.repo_id '
          'LEFT JOIN entries e ON e.repo_id = f.repo_id '
          '  AND e.commit_sha = r.active_commit AND e.path = f.path '
          'LEFT JOIN sources s ON s.repo_id = f.repo_id AND s.blob_sha = e.blob_sha '
          'WHERE f.repo_id = ? ORDER BY f.path',
          variables: [Variable<int>(repoId)],
          readsFrom: {
            db.studyFiles,
            db.repositories,
            db.entries,
            db.sources,
            db.cards,
          },
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              StudyFileView(
                path: row.read<String>('path'),
                blobSha: row.readNullable<String>('blob_sha'),
                size: row.readNullable<int>('size'),
                available: row.read<bool>('available'),
                pinned: row.read<bool>('pinned'),
                setAside: row.read<bool>('set_aside'),
                languageOverride: row.readNullable<String>('language_override'),
              ),
          ],
        );
  }

  Future<List<StudyFileView>> studyFiles(int repoId) =>
      watchStudyFiles(repoId).first;

  /// Text of a stored blob; records the access for cache eviction.
  Future<String?> sourceText(int repoId, String blobSha) async {
    final row =
        await (db.select(db.sources)..where(
              (s) => s.repoId.equals(repoId) & s.blobSha.equals(blobSha),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    // Bookkeeping for the cache limit only: no stream should react to it.
    await db.customUpdate(
      'UPDATE sources SET last_access_utc = ? WHERE repo_id = ? AND blob_sha = ?',
      variables: [
        Variable<DateTime>(_now),
        Variable<int>(repoId),
        Variable<String>(blobSha),
      ],
    );
    return row.content;
  }

  Future<List<Entry>> entries(int repoId, String commitSha) =>
      (db.select(db.entries)..where(
            (e) => e.repoId.equals(repoId) & e.commitSha.equals(commitSha),
          ))
          .get();

  Future<void> setPinned(int repoId, String path, bool pinned) =>
      (db.update(db.studyFiles)
            ..where((f) => f.repoId.equals(repoId) & f.path.equals(path)))
          .write(StudyFilesCompanion(pinned: Value(pinned)));

  Future<void> setLanguageOverride(int repoId, String path, String? language) =>
      (db.update(db.studyFiles)
            ..where((f) => f.repoId.equals(repoId) & f.path.equals(path)))
          .write(StudyFilesCompanion(languageOverride: Value(language)));

  /// Removes a studied path with its cards, history and recordings.
  Future<void> removeStudyFile(int repoId, String path) async {
    final recordings = await db.transaction(() async {
      final cardIds =
          await (db.selectOnly(db.cards)
                ..addColumns([db.cards.cardId])
                ..where(
                  db.cards.repoId.equals(repoId) & db.cards.path.equals(path),
                ))
              .map((r) => r.read(db.cards.cardId)!)
              .get();
      final recordings = await _deleteCardData(cardIds);
      await (db.delete(
        db.studyFiles,
      )..where((f) => f.repoId.equals(repoId) & f.path.equals(path))).go();
      return recordings;
    });
    if (recordings.isNotEmpty) await deleteRecordings?.call(recordings);
  }

  /// Deletes everything stored for a project. Returns relative paths of
  /// recordings, which the caller removes from storage.
  Future<List<String>> deleteProject(int repoId) => db.transaction(() async {
    final cardIds =
        await (db.selectOnly(db.cards)
              ..addColumns([db.cards.cardId])
              ..where(db.cards.repoId.equals(repoId)))
            .map((r) => r.read(db.cards.cardId)!)
            .get();
    final recordings = await _deleteCardData(cardIds);
    final sessionRecordings = await db
        .customSelect(
          'SELECT rel_path FROM recordings WHERE session_id IN '
          '(SELECT session_id FROM sessions WHERE repo_id = ?)',
          variables: [Variable<int>(repoId)],
        )
        .map((r) => r.read<String>('rel_path'))
        .get();
    await db.customStatement(
      'DELETE FROM recordings WHERE session_id IN '
      '(SELECT session_id FROM sessions WHERE repo_id = ?)',
      [repoId],
    );
    await (db.delete(db.sessions)..where((s) => s.repoId.equals(repoId))).go();
    await (db.delete(db.sources)..where((s) => s.repoId.equals(repoId))).go();
    await (db.delete(db.entries)..where((s) => s.repoId.equals(repoId))).go();
    await (db.delete(db.snapshots)..where((s) => s.repoId.equals(repoId))).go();
    await (db.delete(
      db.studyFiles,
    )..where((s) => s.repoId.equals(repoId))).go();
    await (db.delete(
      db.repositories,
    )..where((s) => s.repoId.equals(repoId))).go();
    return {...recordings, ...sessionRecordings}.toList();
  });

  Future<List<String>> _deleteCardData(List<String> cardIds) async {
    if (cardIds.isEmpty) return const [];
    final recordings = await (db.select(
      db.recordings,
    )..where((r) => r.cardId.isIn(cardIds))).map((r) => r.relPath).get();
    await (db.delete(db.recordings)..where((r) => r.cardId.isIn(cardIds))).go();
    await (db.delete(db.notes)..where((n) => n.cardId.isIn(cardIds))).go();
    await (db.delete(db.reviews)..where((r) => r.cardId.isIn(cardIds))).go();
    await (db.delete(db.cards)..where((c) => c.cardId.isIn(cardIds))).go();
    return recordings;
  }

  Future<int> cacheBytes() async {
    final row = await db
        .customSelect(
          'SELECT COALESCE(SUM(size_bytes), 0) AS total FROM sources',
        )
        .getSingle();
    return row.read<int>('total');
  }

  /// Removes least recently used sources until the cache fits [maxBytes].
  /// Pinned files and the sources in [keepBlobs] stay. Returns the number of
  /// removed sources.
  Future<int> enforceCacheLimit(
    int maxBytes, {
    Set<String> keepBlobs = const {},
  }) => db.transaction(() async {
    var total = await cacheBytes();
    if (total <= maxBytes) return 0;
    final rows = await db
        .customSelect(
          'SELECT s.repo_id, s.blob_sha, s.size_bytes FROM sources s '
          'WHERE NOT EXISTS (SELECT 1 FROM study_files f '
          '  JOIN repositories r ON r.repo_id = f.repo_id '
          '  JOIN entries e ON e.repo_id = f.repo_id '
          '    AND e.commit_sha = r.active_commit AND e.path = f.path '
          '  WHERE f.pinned = 1 AND e.repo_id = s.repo_id '
          '    AND e.blob_sha = s.blob_sha) '
          'ORDER BY s.last_access_utc ASC',
        )
        .get();
    var removed = 0;
    for (final row in rows) {
      if (total <= maxBytes) break;
      final blob = row.read<String>('blob_sha');
      if (keepBlobs.contains(blob)) continue;
      final repoId = row.read<int>('repo_id');
      await (db.delete(
        db.sources,
      )..where((s) => s.repoId.equals(repoId) & s.blobSha.equals(blob))).go();
      total -= row.read<int>('size_bytes');
      removed++;
    }
    return removed;
  });

  Future<String?> preference(String key) async => (await (db.select(
    db.preferences,
  )..where((p) => p.key.equals(key))).getSingleOrNull())?.value;

  Stream<String?> watchPreference(String key) => (db.select(
    db.preferences,
  )..where((p) => p.key.equals(key))).watchSingleOrNull().map((p) => p?.value);

  Future<void> setPreference(String key, String? value) async {
    if (value == null) {
      await (db.delete(db.preferences)..where((p) => p.key.equals(key))).go();
    } else {
      await db
          .into(db.preferences)
          .insertOnConflictUpdate(
            PreferencesCompanion.insert(key: key, value: value),
          );
    }
  }

  Stream<Map<String, String>> watchPreferences() => db
      .select(db.preferences)
      .watch()
      .map((rows) => {for (final r in rows) r.key: r.value});
}
