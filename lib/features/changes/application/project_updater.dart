import '../../../core/cancel.dart';
import '../../projects/application/file_downloader.dart';
import '../../projects/application/tree_browser.dart';
import '../../projects/data/library_repository.dart';
import '../../projects/data/repo_source.dart';
import '../../projects/domain/repo_ref.dart';
import '../../source/domain/file_filter.dart';
import '../../study/data/card_repository.dart';
import '../../study/data/session_repository.dart';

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
    this.unstudyableFiles = 0,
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

  /// Changed files that can no longer be studied: in the new version they
  /// are too large, not text, a link or a submodule. When the new version
  /// becomes active, their cards are archived like those of removed files.
  final int unstudyableFiles;

  /// Changed files whose new text could not be downloaded this time, for
  /// example because of the rate limit, the network, or a repository that
  /// was made private or deleted during the update.
  final int missingFiles;
  final int changeCards;
  final RepoSourceException? stoppedBy;
}

/// Moves a project to the newest commit of its default branch. Only the
/// studied files that changed are downloaded. The active version switches
/// only when each of them is stored or can no longer be studied, so a
/// session never mixes versions.
class ProjectUpdater {
  ProjectUpdater(
    this._source,
    this._library,
    this._cards, {
    SessionRepository? sessions,
  }) : _sessions =
           sessions ?? SessionRepository(_library.db, clock: _library.clock);

  final RepoSource _source;
  final LibraryRepository _library;
  final CardRepository _cards;
  final SessionRepository _sessions;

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
    // The tree already tells which files became too large, a link or a
    // submodule; the downloads tell which ones are no longer text.
    final unstudyable = {
      for (final f in changed)
        if (!f.selectable) f.path,
    };
    final toDownload = <FileInfo>[];
    for (final f in changed) {
      if (f.selectable &&
          await _library.sourceText(repoId, f.entry.sha) == null) {
        toDownload.add(f);
      }
    }
    final outcome = await downloadFiles(
      _source,
      ref,
      toDownload,
      cancel: cancel,
      stopWhenNotFound: true,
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
    final lost = [
      for (final f in outcome.files)
        if (_cannotBeStudied(f)) f.file.path,
    ];
    unstudyable.addAll(lost);
    // Only failures that may pass keep the previous version active.
    final missing = toDownload.length - ok.length - lost.length;
    if (missing > 0) {
      // Versions stored after the active one are earlier attempts that never
      // became active: only the newest one is kept.
      final versions = await _library.snapshots(repoId);
      final active = versions.where((s) => s.commitSha == from).firstOrNull;
      await _library.pruneVersions(
        repoId,
        keep: {
          head.commitSha,
          if (active != null)
            for (final s in versions)
              if (!s.fetchedAtUtc.isAfter(active.fetchedAtUtc)) s.commitSha,
        },
      );
      return UpdateResult(
        UpdateState.partial,
        fromCommit: from,
        toCommit: head.commitSha,
        changedFiles: changed.length,
        removedFiles: removed,
        unstudyableFiles: unstudyable.length,
        missingFiles: missing,
        stoppedBy: outcome.stoppedBy,
      );
    }
    await _library.activate(repoId, head.commitSha, setAside: unstudyable);
    await _cards.syncProject(repoId);
    final changeCards = from == null
        ? 0
        : await _cards.addChangeCards(repoId, from, head.commitSha);
    // A session started before the update must not show archived cards.
    await _sessions.dropUnstudyableCards();
    // The previous version stays for "Show changes"; older ones go.
    await _library.pruneVersions(repoId, keep: {if (from != null) from});
    return UpdateResult(
      UpdateState.updated,
      fromCommit: from,
      toCommit: head.commitSha,
      changedFiles: changed.length,
      removedFiles: removed,
      unstudyableFiles: unstudyable.length,
      changeCards: changeCards,
    );
  }

  /// Download results that another attempt will not change: the content is
  /// not text, or the server says the blob is too large. A blob that is not
  /// found is not one of them: the tree listed it moments before, so the
  /// repository was most likely made private or deleted, and its files must
  /// not be set aside for that.
  static bool _cannotBeStudied(DownloadedFile f) =>
      f.problem != null ||
      switch (f.error) {
        RepoSourceException(kind: RepoErrorKind.tooLarge) => true,
        _ => false,
      };
}
