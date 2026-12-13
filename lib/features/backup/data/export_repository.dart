import 'package:drift/drift.dart';

import '../../../app/version.dart';
import '../../../core/clock.dart';
import '../../../core/db/database.dart';
import '../domain/export_data.dart';

/// Collects the user's own notes and ratings. Reads only card metadata,
/// reviews and notes: never sources, card payloads or recordings.
class ExportRepository {
  ExportRepository(this.db, {this.clock = const SystemClock()});

  final AppDatabase db;
  final Clock clock;

  Future<ExportData> collect(ExportOptions options) async {
    final repos = await (db.select(
      db.repositories,
    )..orderBy([(r) => OrderingTerm.asc(r.addedAtUtc)])).get();
    final notes = <String, String>{
      for (final n in await db.select(db.notes).get())
        if (n.body.trim().isNotEmpty) n.cardId: n.body,
    };
    final reviews = <String, List<ExportReview>>{};
    if (options.ratings) {
      final rows = await (db.select(
        db.reviews,
      )..orderBy([(r) => OrderingTerm.asc(r.atUtc)])).get();
      for (final r in rows) {
        (reviews[r.cardId] ??= []).add(
          ExportReview(atUtc: r.atUtc, grade: r.grade),
        );
      }
    }

    final projects = <ExportProject>[];
    for (final repo in repos) {
      final cards =
          await (db.select(db.cards)
                ..where((c) => c.repoId.equals(repo.repoId))
                ..orderBy([
                  (c) => OrderingTerm.asc(c.path),
                  (c) => OrderingTerm.asc(c.startLine),
                ]))
              .get();
      final exported = <ExportCard>[];
      for (final c in cards) {
        final note = options.notes ? notes[c.cardId] : null;
        final rated = options.ratings && (c.reps > 0 || c.status == 'flagged');
        if (note == null && !rated) continue;
        final refs = options.sourceRefs;
        exported.add(
          ExportCard(
            cardId: c.cardId,
            kind: c.kind,
            status: c.status,
            path: refs ? c.path : null,
            startLine: refs ? c.startLine : null,
            endLine: refs ? c.endLine : null,
            step: options.ratings ? c.step : null,
            reps: options.ratings ? c.reps : null,
            lapses: options.ratings ? c.lapses : null,
            dueUtc: options.ratings ? c.dueUtc : null,
            reviews: reviews[c.cardId] ?? const [],
            note: note,
          ),
        );
      }
      if (exported.isEmpty) continue;
      projects.add(
        ExportProject(
          repository: options.sourceRefs ? '${repo.owner}/${repo.name}' : null,
          commit: options.sourceRefs ? repo.activeCommit : null,
          cards: exported,
        ),
      );
    }
    return ExportData(
      exportedAtUtc: clock.now().toUtc(),
      appVersion: appVersion,
      options: options,
      projects: projects,
    );
  }
}
