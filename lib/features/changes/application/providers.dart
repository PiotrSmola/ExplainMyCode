import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/background.dart';
import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../projects/application/providers.dart';
import '../../source/domain/source_text.dart';
import '../../study/application/providers.dart';
import '../domain/line_diff.dart';
import 'project_updater.dart';

final updaterProvider = Provider<ProjectUpdater>(
  (ref) => ProjectUpdater(
    ref.watch(repoSourceProvider),
    ref.watch(libraryProvider),
    ref.watch(cardRepositoryProvider),
  ),
);

final snapshotsProvider = FutureProvider.autoDispose
    .family<List<Snapshot>, int>(
      (ref, repoId) => ref.watch(libraryProvider).snapshots(repoId),
    );

enum ChangeStatus { same, modified, added, removed }

class FileChange {
  const FileChange({
    required this.path,
    required this.status,
    this.oldBlob,
    this.newBlob,
    this.diff,
  });

  final String path;
  final ChangeStatus status;
  final String? oldBlob;
  final String? newBlob;

  /// Null when one of the texts is not stored on the device.
  final LineDiff? diff;
}

/// Studied files compared between two stored versions, without network.
final comparisonProvider = FutureProvider.autoDispose
    .family<List<FileChange>, (int, String, String)>((ref, key) async {
      final (repoId, from, to) = key;
      final library = ref.watch(libraryProvider);
      final runner = ref.watch(backgroundRunnerProvider);
      final files = await library.studyFiles(repoId);
      final oldBlobs = {
        for (final e in await library.entries(repoId, from)) e.path: e.blobSha,
      };
      final newBlobs = {
        for (final e in await library.entries(repoId, to)) e.path: e.blobSha,
      };
      final result = <FileChange>[];
      for (final f in files) {
        final oldBlob = oldBlobs[f.path];
        final newBlob = newBlobs[f.path];
        final status = switch ((oldBlob, newBlob)) {
          (null, null) => null,
          (null, _) => ChangeStatus.added,
          (_, null) => ChangeStatus.removed,
          _ when oldBlob == newBlob => ChangeStatus.same,
          _ => ChangeStatus.modified,
        };
        if (status == null) continue;
        LineDiff? diff;
        if (status == ChangeStatus.modified) {
          final before = await library.sourceText(repoId, oldBlob!);
          final after = await library.sourceText(repoId, newBlob!);
          if (before != null && after != null) {
            final job = _DiffJob(splitLines(before), splitLines(after));
            diff = await runSized(
              runner,
              job.run,
              size: diffCost(job.before, job.after),
              threshold: backgroundDiffCells,
            );
          }
        }
        result.add(
          FileChange(
            path: f.path,
            status: status,
            oldBlob: oldBlob,
            newBlob: newBlob,
            diff: diff,
          ),
        );
      }
      result.sort((a, b) {
        final byStatus = (a.status == ChangeStatus.same ? 1 : 0).compareTo(
          b.status == ChangeStatus.same ? 1 : 0,
        );
        return byStatus != 0 ? byStatus : a.path.compareTo(b.path);
      });
      return result;
    });

/// Two versions of a file, safe to send to another isolate.
class _DiffJob {
  const _DiffJob(this.before, this.after);

  final List<String> before;
  final List<String> after;

  LineDiff run() => diffLines(before, after);
}
