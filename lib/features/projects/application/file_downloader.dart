import '../../../core/cancel.dart';
import '../../source/domain/file_filter.dart';
import '../../source/domain/source_text.dart';
import '../data/repo_source.dart';
import '../domain/repo_ref.dart';

class DownloadedFile {
  const DownloadedFile(this.file, {this.text, this.problem, this.error});

  final FileInfo file;
  final DecodedText? text;
  final DecodeProblem? problem;
  final Object? error;

  bool get ok => text != null;
}

class DownloadOutcome {
  const DownloadOutcome(this.files, {this.stoppedBy});

  final List<DownloadedFile> files;

  /// Set when a rate limit or a lost connection stopped the remaining files,
  /// or a missing file when [downloadFiles] was asked to stop for it.
  final RepoSourceException? stoppedBy;
}

/// Downloads the chosen blobs one after another, so that a failure or a rate
/// limit stops early instead of firing all requests at once. Files finished
/// before the stop are kept.
///
/// With [stopWhenNotFound] a blob that is not found stops the remaining
/// files too: when the tree was listed moments before, the repository has
/// most likely become private or been deleted, and every further request
/// would fail the same way.
Future<DownloadOutcome> downloadFiles(
  RepoSource source,
  RepoRef repo,
  List<FileInfo> files, {
  CancelToken? cancel,
  void Function(int done, int total)? onProgress,
  bool stopWhenNotFound = false,
}) async {
  final results = <DownloadedFile>[];
  for (final file in files) {
    if (cancel?.isCancelled ?? false) throw const CancelledException();
    onProgress?.call(results.length, files.length);
    try {
      final bytes = await source.blob(repo, file.entry.sha, cancel: cancel);
      switch (decodeSource(bytes)) {
        case DecodedText text:
          results.add(DownloadedFile(file, text: text));
        case DecodeFailure(:final problem):
          results.add(DownloadedFile(file, problem: problem));
      }
    } on RepoSourceException catch (error) {
      if (error.kind == RepoErrorKind.cancelled) {
        throw const CancelledException();
      }
      if (error.kind == RepoErrorKind.rateLimited ||
          error.kind == RepoErrorKind.network ||
          error.kind == RepoErrorKind.timeout ||
          (stopWhenNotFound && error.kind == RepoErrorKind.notFound)) {
        onProgress?.call(results.length, files.length);
        return DownloadOutcome(results, stoppedBy: error);
      }
      results.add(DownloadedFile(file, error: error));
    }
  }
  onProgress?.call(results.length, files.length);
  return DownloadOutcome(results);
}
