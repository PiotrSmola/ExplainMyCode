import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// A public repository added by the user.
class Repositories extends Table {
  IntColumn get repoId => integer()();
  TextColumn get owner => text()();
  TextColumn get name => text()();
  TextColumn get defaultBranch => text()();
  TextColumn get description => text().nullable()();
  TextColumn get licenseSpdx => text().nullable()();
  TextColumn get licenseName => text().nullable()();
  TextColumn get language => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  BoolColumn get fork => boolean().withDefault(const Constant(false))();

  /// Built-in example that never touches the network.
  BoolColumn get builtIn => boolean().withDefault(const Constant(false))();

  /// Commit whose files are used for study. Switched only after a complete,
  /// successful download.
  TextColumn get activeCommit => text().nullable()();
  DateTimeColumn get addedAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column> get primaryKey => {repoId};
}

/// One version of a repository: commit and its root tree.
class Snapshots extends Table {
  IntColumn get repoId => integer()();
  TextColumn get commitSha => text()();
  TextColumn get treeSha => text()();
  TextColumn get message => text().nullable()();
  DateTimeColumn get committedAtUtc => dateTime().nullable()();
  DateTimeColumn get fetchedAtUtc => dateTime()();

  /// False when only some directories of a large tree were listed.
  BoolColumn get completeScope => boolean()();

  @override
  Set<Column> get primaryKey => {repoId, commitSha};
}

/// Tree entries known for a snapshot.
class Entries extends Table {
  IntColumn get repoId => integer()();
  TextColumn get commitSha => text()();
  TextColumn get path => text()();
  TextColumn get type => text()();
  TextColumn get mode => text()();
  IntColumn get size => integer().nullable()();
  TextColumn get blobSha => text()();

  @override
  Set<Column> get primaryKey => {repoId, commitSha, path};
}

/// Downloaded text, deduplicated by blob SHA within a repository.
class Sources extends Table {
  IntColumn get repoId => integer()();
  TextColumn get blobSha => text()();
  TextColumn get content => text()();
  TextColumn get encoding => text().withDefault(const Constant('utf-8'))();
  IntColumn get sizeBytes => integer()();
  DateTimeColumn get fetchedAtUtc => dateTime()();
  DateTimeColumn get lastAccessUtc => dateTime()();

  @override
  Set<Column> get primaryKey => {repoId, blobSha};
}

/// Paths chosen for study. They follow the repository across versions.
class StudyFiles extends Table {
  IntColumn get repoId => integer()();
  TextColumn get path => text()();

  /// Language chosen by the user instead of the detected one.
  TextColumn get languageOverride => text().nullable()();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get addedAtUtc => dateTime()();

  @override
  Set<Column> get primaryKey => {repoId, path};
}

@DataClassName('StudyCard')
class Cards extends Table {
  /// Stable identity of one occurrence: repository, path, kind and content.
  TextColumn get cardId => text()();
  IntColumn get repoId => integer()();
  TextColumn get commitSha => text()();
  TextColumn get path => text()();
  TextColumn get blobSha => text()();
  IntColumn get startLine => integer()();
  IntColumn get endLine => integer()();
  TextColumn get kind => text()();

  /// Deduplication key of the content, independent of position.
  TextColumn get fragmentHash => text()();
  IntColumn get generatorVersion => integer()();

  /// Card details as JSON (label, masked line, choices).
  TextColumn get payload => text()();

  /// new, active, archived, flagged.
  TextColumn get status => text().withDefault(const Constant('new'))();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get dueUtc => dateTime().nullable()();
  IntColumn get step => integer().withDefault(const Constant(0))();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  TextColumn get lastGrade => text().nullable()();
  DateTimeColumn get lastReviewUtc => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {cardId};
}

class Reviews extends Table {
  IntColumn get reviewId => integer().autoIncrement()();
  TextColumn get cardId => text()();
  TextColumn get grade => text()();
  DateTimeColumn get atUtc => dateTime()();
  DateTimeColumn get dueUtc => dateTime()();
  IntColumn get step => integer()();
  TextColumn get sessionId => text().nullable()();

  /// Index in the session queue; with [sessionId] makes an answer unique.
  IntColumn get position => integer().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {sessionId, position},
  ];
}

class Sessions extends Table {
  TextColumn get sessionId => text()();
  IntColumn get repoId => integer().nullable()();

  /// study, review or interview.
  TextColumn get mode => text()();

  /// JSON list of card ids.
  TextColumn get queue => text()();
  IntColumn get currentIndex => integer().withDefault(const Constant(0))();

  /// active, finished, abandoned.
  TextColumn get status => text()();
  IntColumn get timeLimitSec => integer().nullable()();
  DateTimeColumn get startedAtUtc => dateTime()();
  DateTimeColumn get finishedAtUtc => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {sessionId};
}

class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get cardId => text()();
  TextColumn get sessionId => text().nullable()();
  TextColumn get body => text()();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();
}

class Recordings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get cardId => text().nullable()();
  TextColumn get sessionId => text().nullable()();

  /// Path relative to the app's recordings directory.
  TextColumn get relPath => text()();
  IntColumn get durationMs => integer()();
  DateTimeColumn get createdAtUtc => dateTime()();
}

class Preferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Repositories,
    Snapshots,
    Entries,
    Sources,
    StudyFiles,
    Cards,
    Reviews,
    Sessions,
    Notes,
    Recordings,
    Preferences,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Database in the app support directory, opened off the UI thread.
  factory AppDatabase.open() => AppDatabase(
    LazyDatabase(() async {
      final dir = await getApplicationSupportDirectory();
      return NativeDatabase.createInBackground(
        File('${dir.path}/explain_my_code.sqlite'),
      );
    }),
  );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      // Each future schema change adds a step here together with a test that
      // keeps existing data.
      throw UnsupportedError('No migration from $from to $to');
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS cards_due ON cards (status, due_utc)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS cards_repo ON cards (repo_id, path)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS reviews_card ON reviews (card_id, at_utc)',
    );
  }
}
