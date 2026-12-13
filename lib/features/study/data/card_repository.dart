import 'package:drift/drift.dart';

import '../../../core/clock.dart';
import '../../../core/db/database.dart';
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
  CardRepository(this.db, this.library, {this.clock = const SystemClock()});

  final AppDatabase db;
  final LibraryRepository library;
  final Clock clock;

  static const _generator = CardGenerator();

  /// Regenerates cards for every studied file of the active version.
  /// Unchanged fragments keep their schedule, even when they moved; cards
  /// whose text disappeared are archived, not deleted.
  Future<CardSyncResult> syncProject(int repoId) async {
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
  }) {
    final source = SourceFile(
      path: path,
      language: effectiveLanguage(path, languageOverride),
      lines: splitLines(text),
    );
    final drafts = _generator.generate(source, repoId: repoId);
    return _store(
      repoId,
      commitSha,
      path,
      blobSha,
      drafts,
      archiveMissing: true,
    );
  }

  /// Adds cards for a range the user selected.
  Future<int> addManualCards({
    required int repoId,
    required String path,
    required int startLine,
    required int endLine,
  }) async {
    final repo = await library.repository(repoId);
    final files = await library.studyFiles(repoId);
    final file = files.where((f) => f.path == path).firstOrNull;
    if (repo?.activeCommit == null || file?.blobSha == null) return 0;
    final text = await library.sourceText(repoId, file!.blobSha!);
    if (text == null) return 0;
    final source = SourceFile(
      path: path,
      language: effectiveLanguage(path, file.languageOverride),
      lines: splitLines(text),
    );
    final drafts = _generator.generate(
      source,
      repoId: repoId,
      fragments: [manualFragment(source, startLine, endLine)],
    );
    final r = await _store(
      repoId,
      repo!.activeCommit!,
      path,
      file.blobSha!,
      drafts,
      archiveMissing: false,
    );
    return r.added + r.kept;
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
      final drafts = changeDrafts(
        repoId: repoId,
        path: file.path,
        language: effectiveLanguage(file.path, file.languageOverride),
        before: splitLines(before),
        after: splitLines(after),
        maxCards: (maxTotal - added).clamp(0, 3),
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

  Future<CardSyncResult> _store(
    int repoId,
    String commitSha,
    String path,
    String blobSha,
    List<CardDraft> drafts, {
    required bool archiveMissing,
  }) {
    final now = clock.now().toUtc();
    return db.transaction(() async {
      final existing = await (db.select(
        db.cards,
      )..where((c) => c.repoId.equals(repoId) & c.path.equals(path))).get();
      final byId = {for (final c in existing) c.cardId: c};
      var added = 0;
      var kept = 0;
      for (final d in drafts) {
        final old = byId.remove(d.cardId);
        if (old == null) {
          await db
              .into(db.cards)
              .insert(
                CardsCompanion.insert(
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
                  payload: d.payload.toJson(),
                  createdAtUtc: now,
                ),
                mode: InsertMode.insertOrIgnore,
              );
          added++;
        } else {
          await (db.update(
            db.cards,
          )..where((c) => c.cardId.equals(d.cardId))).write(
            CardsCompanion(
              commitSha: Value(commitSha),
              blobSha: Value(blobSha),
              startLine: Value(d.startLine),
              endLine: Value(d.endLine),
              payload: Value(d.payload.toJson()),
              generatorVersion: const Value(generatorVersion),
              status: Value(
                old.status == 'archived'
                    ? (old.reps > 0 ? 'active' : 'new')
                    : old.status,
              ),
            ),
          );
          kept++;
        }
      }
      var archived = 0;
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
          await (db.update(db.cards)
                ..where((c) => c.cardId.equals(stale.cardId)))
              .write(const CardsCompanion(status: Value('archived')));
          archived++;
        }
      }
      return CardSyncResult(added: added, kept: kept, archived: archived);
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
