import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/background.dart';
import '../../../core/clock.dart';
import '../../../core/db/database.dart';
import '../../changes/domain/line_diff.dart';
import '../../projects/data/library_repository.dart';
import '../../source/domain/source_text.dart';
import '../domain/cards.dart';
import '../domain/fragments.dart';

class CardSyncResult {
  const CardSyncResult({this.added = 0, this.kept = 0, this.archived = 0});

  final int added;
  final int kept;
  final int archived;
}

/// A card with the text it refers to, ready to be shown.
class LoadedCard {
  const LoadedCard({
    required this.card,
    required this.payload,
    required this.lines,
    required this.repository,
  });

  final StudyCard card;
  final CardPayload payload;

  /// All lines of the source file of the card's version.
  final List<String> lines;
  final Repository repository;

  CardKind get kind => CardKind.values.byName(card.kind);

  List<String> get fragment => lines.sublist(card.startLine - 1, card.endLine);
}

/// Keeps cards in step with stored sources.
class CardRepository {
  CardRepository(
    this.db,
    this.library, {
    this.clock = const SystemClock(),
    this.runner = runInIsolate,
  });

  final AppDatabase db;
  final LibraryRepository library;
  final Clock clock;

  /// Runs generation for large files away from the UI isolate.
  final BackgroundRunner runner;

  /// Files with more characters are turned into cards in another isolate.
  static const backgroundChars = 8 * 1024;

  static const _cardsPerBatch = 500;

  /// The latest sync of each project, see [syncProject].
  final _syncs = <int, Future<void>>{};

  /// Regenerates cards for every studied file of the active version.
  /// Unchanged fragments keep their schedule, even when they moved; cards
  /// whose text disappeared are archived, not deleted.
  ///
  /// Syncs of one project run one after another, so the last one requested
  /// decides, for example after the language of a file changed twice.
  Future<CardSyncResult> syncProject(int repoId) {
    final previous = _syncs[repoId] ?? Future<void>.value();
    final sync = previous.then((_) => _syncProject(repoId));
    final done = sync.then<void>((_) {}, onError: (Object _) {});
    _syncs[repoId] = done;
    unawaited(
      done.whenComplete(() {
        if (identical(_syncs[repoId], done)) _syncs.remove(repoId);
      }),
    );
    return sync;
  }

  Future<CardSyncResult> _syncProject(int repoId) async {
    final repo = await library.repository(repoId);
    final commit = repo?.activeCommit;
    if (repo == null || commit == null) return const CardSyncResult();
    final files = await library.studyFiles(repoId);
    var added = 0;
    var kept = 0;
    var archived = 0;
    for (final file in files) {
      if (file.blobSha == null) {
        // The path no longer exists in the active version.
        archived +=
            await (db.update(db.cards)..where(
                  (c) =>
                      c.repoId.equals(repoId) &
                      c.path.equals(file.path) &
                      c.status.isNotIn(['archived']),
                ))
                .write(const CardsCompanion(status: Value('archived')));
        continue;
      }
      if (!file.available) continue;
      final text = await library.sourceText(repoId, file.blobSha!);
      if (text == null) continue;
      final r = await _syncFile(
        repoId: repoId,
        commitSha: commit,
        path: file.path,
        blobSha: file.blobSha!,
        text: text,
        languageOverride: file.languageOverride,
      );
      added += r.added;
      kept += r.kept;
      archived += r.archived;
    }
    return CardSyncResult(added: added, kept: kept, archived: archived);
  }

  Future<CardSyncResult> _syncFile({
    required int repoId,
    required String commitSha,
    required String path,
    required String blobSha,
    required String text,
    String? languageOverride,
  }) async {
    final drafts = await _generate(
      _GenerationJob(
        repoId: repoId,
        path: path,
        text: text,
        languageOverride: languageOverride,
      ),
    );
    return _store(
      repoId,
      commitSha,
      path,
      blobSha,
      drafts,
      archiveMissing: true,
    );
  }

  /// Adds cards for a range the user selected. [created] counts the cards
  /// that were not there before; [existing] counts cards the range already
  /// had, which stay exactly as they were.
  Future<({int created, int existing})> addManualCards({
    required int repoId,
    required String path,
    required int startLine,
    required int endLine,
  }) async {
    const nothing = (created: 0, existing: 0);
    final repo = await library.repository(repoId);
    final files = await library.studyFiles(repoId);
    final file = files.where((f) => f.path == path).firstOrNull;
    if (repo?.activeCommit == null || file?.blobSha == null) return nothing;
    final text = await library.sourceText(repoId, file!.blobSha!);
    if (text == null) return nothing;
    final drafts = await _generate(
      _GenerationJob(
        repoId: repoId,
        path: path,
        text: text,
        languageOverride: file.languageOverride,
        manualRange: (startLine, endLine),
      ),
    );
    if (drafts.isEmpty) return nothing;
    // Card ids follow the text, so lines that already have a card, automatic
    // or own, produce the same id. That card keeps its content; only an
    // archived one may come back.
    final existingIds =
        await (db.selectOnly(db.cards)
              ..addColumns([db.cards.cardId])
              ..where(
                db.cards.repoId.equals(repoId) &
                    db.cards.path.equals(path) &
                    db.cards.cardId.isIn([for (final d in drafts) d.cardId]) &
                    db.cards.status.isNotIn(['archived']),
              ))
            .map((row) => row.read(db.cards.cardId)!)
            .get();
    final fresh = [
      for (final d in drafts)
        if (!existingIds.contains(d.cardId)) d,
    ];
    if (fresh.isNotEmpty) {
      await _store(
        repoId,
        repo!.activeCommit!,
        path,
        file.blobSha!,
        fresh,
        archiveMissing: false,
      );
    }
    return (created: fresh.length, existing: drafts.length - fresh.length);
  }

  /// Adds cards for parts of studied files that differ between two stored
  /// versions. Both texts must be on the device. Returns the number of new
  /// cards.
  Future<int> addChangeCards(
    int repoId,
    String fromCommit,
    String toCommit, {
    int maxTotal = 10,
  }) async {
    final files = await library.studyFiles(repoId);
    final oldEntries = {
      for (final e in await library.entries(repoId, fromCommit))
        e.path: e.blobSha,
    };
    final newEntries = {
      for (final e in await library.entries(repoId, toCommit))
        e.path: e.blobSha,
    };
    var added = 0;
    for (final file in files) {
      if (added >= maxTotal) break;
      final oldBlob = oldEntries[file.path];
      final newBlob = newEntries[file.path];
      if (oldBlob == null || newBlob == null || oldBlob == newBlob) continue;
      final before = await library.sourceText(repoId, oldBlob);
      final after = await library.sourceText(repoId, newBlob);
      if (before == null || after == null) continue;
      final job = _ChangeJob(
        repoId: repoId,
        path: file.path,
        languageOverride: file.languageOverride,
        before: splitLines(before),
        after: splitLines(after),
        maxCards: (maxTotal - added).clamp(0, 3),
      );
      final drafts = await runSized(
        runner,
        job.run,
        size: diffCost(job.before, job.after),
        threshold: backgroundDiffCells,
      );
      final r = await _store(
        repoId,
        toCommit,
        file.path,
        newBlob,
        drafts,
        archiveMissing: false,
      );
      added += r.added;
    }
    return added;
  }

  /// Generates at once for small files and with [runner] for large ones.
  Future<List<CardDraft>> _generate(_GenerationJob job) => runSized(
    runner,
    job.run,
    size: job.text.length,
    threshold: backgroundChars,
  );

  Future<CardSyncResult> _store(
    int repoId,
    String commitSha,
    String path,
    String blobSha,
    List<CardDraft> drafts, {
    required bool archiveMissing,
  }) {
    final now = clock.now().toUtc();
    // Identical code in one file gives the same card id: one card is stored
    // and counted.
    final seen = <String>{};
    final unique = [
      for (final d in drafts)
        if (seen.add(d.cardId)) d,
    ];
    return db.transaction(() async {
      // Cards of a large file take a while: in the meantime the project may
      // have moved to another version, stopped studying the file or been
      // deleted. Only what is still studied gets cards.
      final repo = await library.repository(repoId);
      final studied =
          await (db.select(db.studyFiles)
                ..where((f) => f.repoId.equals(repoId) & f.path.equals(path)))
              .getSingleOrNull();
      if (repo?.activeCommit != commitSha || studied == null) {
        return const CardSyncResult();
      }
      final existing = await (db.select(
        db.cards,
      )..where((c) => c.repoId.equals(repoId) & c.path.equals(path))).get();
      final byId = {for (final c in existing) c.cardId: c};
      var added = 0;
      // Cards are written in batches: a few round trips instead of one per
      // card, and the UI isolate can draw a frame between the batches.
      for (var i = 0; i < unique.length; i += _cardsPerBatch) {
        final writes = <void Function(Batch)>[];
        final end = math.min(i + _cardsPerBatch, unique.length);
        for (final d in unique.sublist(i, end)) {
          final old = byId.remove(d.cardId);
          final payload = d.payload.toJson();
          if (old == null) {
            final row = CardsCompanion.insert(
              cardId: d.cardId,
              repoId: repoId,
              commitSha: commitSha,
              path: path,
              blobSha: blobSha,
              startLine: d.startLine,
              endLine: d.endLine,
              kind: d.kind.name,
              fragmentHash: d.fragmentHash,
              generatorVersion: generatorVersion,
              payload: payload,
              createdAtUtc: now,
            );
            writes.add(
              (b) => b.insert(db.cards, row, mode: InsertMode.insertOrIgnore),
            );
            added++;
            continue;
          }
          final status = old.status == 'archived'
              ? (old.reps > 0 ? 'active' : 'new')
              : old.status;
          if (old.commitSha == commitSha &&
              old.blobSha == blobSha &&
              old.startLine == d.startLine &&
              old.endLine == d.endLine &&
              old.payload == payload &&
              old.generatorVersion == generatorVersion &&
              old.status == status) {
            // Already stored like this, as for unchanged files on a resync.
            continue;
          }
          final row = CardsCompanion(
            commitSha: Value(commitSha),
            blobSha: Value(blobSha),
            startLine: Value(d.startLine),
            endLine: Value(d.endLine),
            payload: Value(payload),
            generatorVersion: const Value(generatorVersion),
            status: Value(status),
          );
          writes.add(
            (b) => b.update(
              db.cards,
              row,
              where: (c) => c.cardId.equals(old.cardId),
            ),
          );
        }
        await _write(writes);
      }
      final archive = <void Function(Batch)>[];
      if (archiveMissing) {
        for (final stale in byId.values) {
          if (stale.status == 'archived') continue;
          // Manual and change cards stay as long as their text is unchanged.
          if (stale.blobSha == blobSha &&
              (stale.kind == CardKind.change.name ||
                  CardPayload.fromJson(stale.payload).recognition ==
                      Recognition.manual)) {
            continue;
          }
          archive.add(
            (b) => b.update(
              db.cards,
              const CardsCompanion(status: Value('archived')),
              where: (c) => c.cardId.equals(stale.cardId),
            ),
          );
        }
        await _write(archive);
      }
      return CardSyncResult(
        added: added,
        kept: unique.length - added,
        archived: archive.length,
      );
    });
  }

  Future<void> _write(List<void Function(Batch)> writes) async {
    if (writes.isEmpty) return;
    await db.batch((batch) {
      for (final write in writes) {
        write(batch);
      }
    });
  }

  Future<void> setStatus(String cardId, String status) =>
      (db.update(db.cards)..where((c) => c.cardId.equals(cardId))).write(
        CardsCompanion(status: Value(status)),
      );

  /// Brings a flagged card back: to learning if it was reviewed before,
  /// otherwise to new cards.
  Future<void> restore(String cardId) => db.customUpdate(
    "UPDATE cards SET status = CASE WHEN reps > 0 THEN 'active' ELSE 'new' END "
    "WHERE card_id = ? AND status = 'flagged'",
    variables: [Variable.withString(cardId)],
    updates: {db.cards},
  );

  /// Cards shown in the card browser: studied, new and flagged ones.
  Stream<List<StudyCard>> watchBrowsableCards(int repoId) =>
      (db.select(db.cards)
            ..where(
              (c) =>
                  c.repoId.equals(repoId) &
                  c.status.isIn(['new', 'active', 'flagged']),
            )
            ..orderBy([
              (c) => OrderingTerm.asc(c.path),
              (c) => OrderingTerm.asc(c.startLine),
            ]))
          .watch();

  Stream<List<StudyCard>> watchProjectCards(int repoId) =>
      (db.select(db.cards)
            ..where(
              (c) => c.repoId.equals(repoId) & c.status.isIn(['new', 'active']),
            )
            ..orderBy([
              (c) => OrderingTerm.asc(c.path),
              (c) => OrderingTerm.asc(c.startLine),
            ]))
          .watch();

  Future<StudyCard?> card(String cardId) => (db.select(
    db.cards,
  )..where((c) => c.cardId.equals(cardId))).getSingleOrNull();

  /// Loads a card together with its stored text. Returns null when the text
  /// is no longer available offline.
  Future<LoadedCard?> load(String cardId) async {
    final card = await this.card(cardId);
    if (card == null) return null;
    final repo = await library.repository(card.repoId);
    if (repo == null) return null;
    final text = await library.sourceText(card.repoId, card.blobSha);
    if (text == null) return null;
    final lines = splitLines(text);
    if (card.endLine > lines.length) return null;
    return LoadedCard(
      card: card,
      payload: CardPayload.fromJson(card.payload),
      lines: lines,
      repository: repo,
    );
  }
}

/// Cards for one file, from plain data only, so that the work can move to
/// another isolate.
class _GenerationJob {
  const _GenerationJob({
    required this.repoId,
    required this.path,
    required this.text,
    this.languageOverride,
    this.manualRange,
  });

  final int repoId;
  final String path;
  final String text;
  final String? languageOverride;

  /// Lines the user selected; null for all fragments of the file.
  final (int, int)? manualRange;

  List<CardDraft> run() {
    final source = SourceFile(
      path: path,
      language: effectiveLanguage(path, languageOverride),
      lines: splitLines(text),
    );
    final range = manualRange;
    return const CardGenerator().generate(
      source,
      repoId: repoId,
      fragments: range == null
          ? null
          : [manualFragment(source, range.$1, range.$2)],
    );
  }
}

/// Change cards for one file, from plain data only.
class _ChangeJob {
  const _ChangeJob({
    required this.repoId,
    required this.path,
    required this.before,
    required this.after,
    required this.maxCards,
    this.languageOverride,
  });

  final int repoId;
  final String path;
  final List<String> before;
  final List<String> after;
  final int maxCards;
  final String? languageOverride;

  List<CardDraft> run() => changeDrafts(
    repoId: repoId,
    path: path,
    language: effectiveLanguage(path, languageOverride),
    before: before,
    after: after,
    maxCards: maxCards,
  );
}
