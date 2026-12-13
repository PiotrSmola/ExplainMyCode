import 'dart:convert';

import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';

/// In-memory repository source with synthetic content. It never uses the
/// network, so tests do not consume the GitHub request budget.
class FakeRepoSource implements RepoSource {
  FakeRepoSource({
    Map<RepoRef, RepoMetadata>? metadata,
    this.files = const {},
    this.headSha = 'c0ffee0000000000000000000000000000000001',
    this.treeSha = 'tree000000000000000000000000000000000001',
    this.error,
  }) : _metadata = metadata ?? {};

  final Map<RepoRef, RepoMetadata> _metadata;

  /// Path → text content of the current synthetic commit. Tests may replace
  /// it together with [headSha] to simulate a new version.
  Map<String, String> files;
  String headSha;
  String treeSha;

  /// When set, blob downloads fail with this error.
  RepoSourceException? blobError;

  /// When set, every call fails with this error.
  RepoSourceException? error;

  final calls = <String>[];

  static String shaFor(String content) =>
      content.hashCode.toUnsigned(32).toRadixString(16).padLeft(40, '0');

  @override
  Future<RepoMetadata> metadata(RepoRef ref, {CancelToken? cancel}) async {
    calls.add('metadata ${ref.fullName}');
    if (error != null) throw error!;
    final value = _metadata[ref];
    if (value == null) throw const RepoSourceException(RepoErrorKind.notFound);
    return value;
  }

  @override
  Future<RepoHead?> head(
    RepoRef ref, {
    String? branch,
    CancelToken? cancel,
  }) async {
    calls.add('head ${ref.fullName}');
    if (error != null) throw error!;
    if (files.isEmpty) return null;
    return RepoHead(commitSha: headSha, treeSha: treeSha);
  }

  @override
  Future<RepoTree> tree(
    RepoRef ref,
    String treeSha, {
    bool recursive = true,
    String prefix = '',
    CancelToken? cancel,
  }) async {
    calls.add('tree $treeSha');
    if (error != null) throw error!;
    final dirs = <String>{};
    final entries = <TreeEntry>[];
    for (final MapEntry(:key, :value) in files.entries) {
      final parts = key.split('/');
      for (var i = 1; i < parts.length; i++) {
        dirs.add(parts.take(i).join('/'));
      }
      entries.add(
        TreeEntry(
          path: key,
          type: TreeEntryType.blob,
          mode: '100644',
          sha: shaFor(value),
          size: utf8.encode(value).length,
        ),
      );
    }
    for (final dir in dirs) {
      entries.add(
        TreeEntry(
          path: dir,
          type: TreeEntryType.tree,
          mode: '040000',
          sha: shaFor(dir),
        ),
      );
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    return RepoTree(sha: treeSha, entries: entries, truncated: false);
  }

  @override
  Future<List<int>> blob(
    RepoRef ref,
    String blobSha, {
    CancelToken? cancel,
  }) async {
    calls.add('blob $blobSha');
    if (error != null) throw error!;
    if (blobError != null) throw blobError!;
    for (final content in files.values) {
      if (shaFor(content) == blobSha) return utf8.encode(content);
    }
    throw const RepoSourceException(RepoErrorKind.notFound);
  }

  @override
  Future<CommitDetail> commit(
    RepoRef ref,
    String sha, {
    CancelToken? cancel,
  }) async {
    calls.add('commit $sha');
    if (error != null) throw error!;
    return CommitDetail(
      sha: sha,
      parents: const [],
      files: const [],
      filesComplete: true,
    );
  }

  @override
  RateLimitStatus? get rateLimit => null;

  @override
  void close() {}
}

const sampleRepo = RepoRef('octo-org', 'sample.app');

const sampleMetadata = RepoMetadata(
  id: 42,
  owner: 'octo-org',
  name: 'sample.app',
  defaultBranch: 'main',
  description: 'Synthetic repository for tests',
  licenseSpdx: 'MIT',
  licenseName: 'MIT License',
  language: 'Python',
);
