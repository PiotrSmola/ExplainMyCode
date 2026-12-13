import '../../../core/cancel.dart';
import '../../source/domain/file_filter.dart';
import '../data/library_repository.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import 'file_downloader.dart';
import 'tree_browser.dart';

class ImportResult {
  const ImportResult(this.outcome, this.savedCount);

  final DownloadOutcome outcome;
  final int savedCount;
}

/// Hook that turns newly stored files into cards.
typedef AfterImport = Future<void> Function(int repoId, String commitSha);

/// Downloads chosen files and stores them with the version they belong to.
/// The active version changes only after the text is safely stored.
class ProjectImporter {
  ProjectImporter(this._source, this._library, {this.afterImport});

  final RepoSource _source;
  final LibraryRepository _library;
  final AfterImport? afterImport;

  Future<ImportResult> importFiles({
    required RepoMetadata metadata,
    required TreeBrowser browser,
    required List<FileInfo> files,
    CancelToken? cancel,
    void Function(int done, int total)? onProgress,
  }) async {
    final outcome = await downloadFiles(
      _source,
      browser.repo,
      files,
      cancel: cancel,
      onProgress: onProgress,
    );
    final ok = outcome.files.where((f) => f.ok).toList();
    if (ok.isEmpty) return ImportResult(outcome, 0);
    if (cancel?.isCancelled ?? false) throw const CancelledException();
    await _library.saveSnapshot(
      metadata: metadata,
      head: browser.head,
      entries: browser.knownEntries,
      complete: browser.complete,
    );
    await _library.saveSources(metadata.id, [
      for (final f in ok)
        DownloadedSource(f.file.path, f.file.entry.sha, f.text!.text),
    ]);
    final current = await _library.repository(metadata.id);
    if (current?.activeCommit == null ||
        current!.activeCommit == browser.head.commitSha) {
      await _library.activate(metadata.id, browser.head.commitSha);
    }
    await afterImport?.call(metadata.id, browser.head.commitSha);
    return ImportResult(outcome, ok.length);
  }
}
