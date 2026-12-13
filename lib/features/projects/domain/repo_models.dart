/// Immutable data returned by a repository source.
library;

import 'repo_ref.dart';

class RepoMetadata {
  const RepoMetadata({
    required this.id,
    required this.owner,
    required this.name,
    required this.defaultBranch,
    this.isPrivate = false,
    this.archived = false,
    this.fork = false,
    this.description,
    this.licenseSpdx,
    this.licenseName,
    this.language,
    this.sizeKb = 0,
  });

  final int id;
  final String owner;
  final String name;
  final String defaultBranch;
  final bool isPrivate;
  final bool archived;
  final bool fork;
  final String? description;
  final String? licenseSpdx;
  final String? licenseName;
  final String? language;
  final int sizeKb;

  String get fullName => '$owner/$name';

  RepoRef get repoRef => RepoRef(owner, name);
}

/// Latest commit of a branch together with its root tree.
class RepoHead {
  const RepoHead({
    required this.commitSha,
    required this.treeSha,
    this.committedAt,
    this.message,
  });

  final String commitSha;
  final String treeSha;
  final DateTime? committedAt;
  final String? message;
}

enum TreeEntryType { blob, tree, submodule, other }

class TreeEntry {
  const TreeEntry({
    required this.path,
    required this.type,
    required this.mode,
    required this.sha,
    this.size,
  });

  final String path;
  final TreeEntryType type;
  final String mode;
  final String sha;
  final int? size;

  String get name => path.substring(path.lastIndexOf('/') + 1);

  bool get isRegularFile =>
      type == TreeEntryType.blob && (mode == '100644' || mode == '100755');

  bool get isSymlink => mode == '120000';
}

class RepoTree {
  const RepoTree({
    required this.sha,
    required this.entries,
    required this.truncated,
  });

  final String sha;
  final List<TreeEntry> entries;

  /// GitHub returned only part of the tree, or the app stopped reading it.
  final bool truncated;
}

class CommitFile {
  const CommitFile({
    required this.filename,
    required this.status,
    this.previousFilename,
    this.additions = 0,
    this.deletions = 0,
    this.patch,
  });

  final String filename;
  final String status;
  final String? previousFilename;
  final int additions;
  final int deletions;

  /// Missing for binary files and for large diffs.
  final String? patch;
}

class CommitDetail {
  const CommitDetail({
    required this.sha,
    required this.parents,
    required this.files,
    required this.filesComplete,
    this.message,
    this.committedAt,
  });

  final String sha;
  final List<String> parents;
  final List<CommitFile> files;

  /// False when GitHub paginated the file list and only a part was read.
  final bool filesComplete;
  final String? message;
  final DateTime? committedAt;

  bool get isMerge => parents.length > 1;
}

/// Request budget announced by the API in its response headers.
class RateLimitStatus {
  const RateLimitStatus({
    required this.limit,
    required this.remaining,
    required this.resetAt,
  });

  final int limit;
  final int remaining;
  final DateTime resetAt;
}
