import '../../../core/cancel.dart';
import '../../projects/application/file_downloader.dart';
import '../../projects/application/tree_browser.dart';
import '../../projects/data/library_repository.dart';
import '../../projects/data/repo_source.dart';
import '../../projects/domain/repo_ref.dart';
import '../../source/domain/file_filter.dart';
import '../../study/data/card_repository.dart';

enum UpdateState {
  /// The stored version is the newest one.
  upToDate,

  /// The new version is stored and active.
  updated,

  /// The new version is stored, but some changed files could not be
  /// downloaded, so the previous version stays active.
  partial,

  /// The project's owner/name now belongs to another repository, for
  /// example after the original was deleted and the name taken again.
  /// Nothing was changed.
  otherRepository,
}

class UpdateResult {
  const UpdateResult(
    this.state, {
    this.fromCommit,
    this.toCommit,
    this.changedFiles = 0,
    this.removedFiles = 0,
    this.missingFiles = 0,
    this.changeCards = 0,
    this.stoppedBy,
  });

  final UpdateState state;
  final String? fromCommit;
  final String? toCommit;

  /// Studied files with different content in the new version.
  final int changedFiles;

  /// Studied files that no longer exist in the new version.
  final int removedFiles;

  /// Changed files whose new text is not stored yet.
  final int missingFiles;
  final int changeCards;
  final RepoSourceException? stoppedBy;
}

/// Moves a project to the newest commit of its default branch. Only the
/// studied files that changed are downloaded. The active version switches
/// only when all of them are stored, so a session never mixes versions.
class ProjectUpdater {
  ProjectUpdater(this._source, this._library, this._cards);

  final RepoSource _source;
  final LibraryRepository _library;
  final CardRepository _cards;

  Future<UpdateResult> update(int repoId, {CancelToken? cancel}) async {
    final repo = await _library.repository(repoId);
    if (repo == null || repo.builtIn) {
      return const UpdateResult(UpdateState.upToDate);
    }
    final from = repo.activeCommit;
    final ref = RepoRef(repo.owner, repo.name);
    final metadata = await _source.metadata(ref, cancel: cancel);
    // The name is resolved again on every check, so it can lead to another
    // repository. Its history must never be stored under this project.
    if (metadata.id != repoId) {
      return UpdateResult(UpdateState.otherRepository, fromCommit: from);
    }
    if (metadata.isPrivate) {
      throw const RepoSourceException(RepoErrorKind.notPublic);
    }
    final head = await _source.head(
      ref,
      branch: metadata.defaultBranch,
      cancel: cancel,
    );
    if (head == null) throw const RepoSourceException(RepoErrorKind.notFound);
    if (head.commitSha == from) {
      return UpdateResult(
        UpdateState.upToDate,
        fromCommit: from,
        toCommit: from,
      );
    }

    final browser = TreeBrowser(_source, ref, head);
    await browser.load(cancel: cancel);
    final studied = await _library.studyFiles(repoId);
    // A partial tree lists folders on demand: open those of studied files.
    if (!browser.complete) {
      final dirs = {
        for (final f in studied)
          f.path.contains('/')
              ? f.path.substring(0, f.path.lastIndexOf('/'))
              : '',
      };
      for (final dir in dirs) {
        try {
          await browser.list(dir, cancel: cancel);
        } on RepoSourceException catch (e) {
          // A folder removed in the new version is fine; other errors stop.
          if (e.kind != RepoErrorKind.notFound) rethrow;
        }
      }
    }
    final newFiles = {for (final f in browser.classifiedFiles()) f.path: f};
    final oldBlobs = {
      if (from != null)
        for (final e in await _library.entries(repoId, from)) e.path: e.blobSha,
    };

    final changed = <FileInfo>[];
    var removed = 0;
    for (final f in studied) {
      final next = newFiles[f.path];
      if (next == null) {
        removed++;
        continue;
      }
      if (next.entry.sha != oldBlobs[f.path]) changed.add(next);
    }
    final toDownload = <FileInfo>[];
    for (final f in changed) {
      if (await _library.sourceText(repoId, f.entry.sha) == null) {
        toDownload.add(f);
      }
    }
    final outcome = await downloadFiles(
      _source,
      ref,
      toDownload,
      cancel: cancel,
    );
    if (cancel?.isCancelled ?? false) throw const CancelledException();

    await _library.saveSnapshot(
      metadata: metadata,
      head: head,
      entries: browser.knownEntries,
      complete: browser.complete,
    );
    final ok = outcome.files.where((f) => f.ok).toList();
    await _library.saveSources(repoId, [
      for (final f in ok)
        DownloadedSource(f.file.path, f.file.entry.sha, f.text!.text),
    ]);
    final missing = toDownload.length - ok.length;
    if (missing > 0) {
      return UpdateResult(
        UpdateState.partial,
        fromCommit: from,
        toCommit: head.commitSha,
        changedFiles: changed.length,
        removedFiles: removed,
        missingFiles: missing,
        stoppedBy: outcome.stoppedBy,
      );
    }
    await _library.activate(repoId, head.commitSha);
    await _cards.syncProject(repoId);
    final changeCards = from == null
        ? 0
        : await _cards.addChangeCards(repoId, from, head.commitSha);
    return UpdateResult(
      UpdateState.updated,
      fromCommit: from,
      toCommit: head.commitSha,
      changedFiles: changed.length,
      removedFiles: removed,
      changeCards: changeCards,
    );
  }
}
