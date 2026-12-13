import '../../../core/cancel.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';

/// Read-only access to a public repository. Implementations never execute
/// downloaded content.
abstract interface class RepoSource {
  Future<RepoMetadata> metadata(RepoRef ref, {CancelToken? cancel});

  /// Latest commit of [branch], or of the default branch. Returns null for a
  /// repository without any commit.
  Future<RepoHead?> head(RepoRef ref, {String? branch, CancelToken? cancel});

  /// Lists a tree. Without [recursive] only one directory is listed and
  /// [prefix] is prepended to the returned paths.
  Future<RepoTree> tree(
    RepoRef ref,
    String treeSha, {
    bool recursive = true,
    String prefix = '',
    CancelToken? cancel,
  });

  /// Raw content of one blob.
  Future<List<int>> blob(RepoRef ref, String blobSha, {CancelToken? cancel});

  Future<CommitDetail> commit(RepoRef ref, String sha, {CancelToken? cancel});

  /// Last request budget reported by the server, if known.
  RateLimitStatus? get rateLimit;

  void close();
}

enum RepoErrorKind {
  notFound,
  notPublic,
  rateLimited,
  forbidden,
  network,
  timeout,
  server,
  tooLarge,
  invalidResponse,
  cancelled,
}

class RepoSourceException implements Exception {
  const RepoSourceException(this.kind, {this.status, this.retryAt});

  final RepoErrorKind kind;
  final int? status;

  /// When the server allows the next request, for rate limits.
  final DateTime? retryAt;

  @override
  String toString() => 'RepoSourceException($kind, status: $status)';
}
