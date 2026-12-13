import '../../../core/cancel.dart';
import '../../source/domain/file_filter.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';

/// Lists the files of one commit. Uses the recursive tree when GitHub
/// returns it whole, otherwise reads single directories on demand.
class TreeBrowser {
  TreeBrowser(this._source, this.repo, this.head);

  final RepoSource _source;
  final RepoRef repo;
  final RepoHead head;

  /// True when every file of the commit is known.
  bool complete = false;

  final _directories = <String, List<TreeEntry>>{};
  List<TreeEntry> _all = const [];

  /// Every file entry seen so far.
  List<TreeEntry> get knownEntries =>
      complete ? _all : _directories.values.expand((e) => e).toList();

  Future<void> load({CancelToken? cancel}) async {
    final tree = await _source.tree(repo, head.treeSha, cancel: cancel);
    if (!tree.truncated) {
      complete = true;
      _all = tree.entries;
      return;
    }
    complete = false;
    _directories[''] = (await _source.tree(
      repo,
      head.treeSha,
      recursive: false,
      cancel: cancel,
    )).entries;
  }

  bool isLoaded(String dir) => complete || _directories.containsKey(dir);

  /// Direct children of [dir] ('' for the root).
  Future<List<TreeEntry>> list(String dir, {CancelToken? cancel}) async {
    if (complete) {
      final prefix = dir.isEmpty ? '' : '$dir/';
      return _all
          .where(
            (e) =>
                e.path.startsWith(prefix) &&
                !e.path.substring(prefix.length).contains('/'),
          )
          .toList();
    }
    final cached = _directories[dir];
    if (cached != null) return cached;
    final parent = dir.contains('/')
        ? dir.substring(0, dir.lastIndexOf('/'))
        : '';
    final siblings = await list(parent, cancel: cancel);
    final node = siblings.firstWhere(
      (e) => e.path == dir && e.type == TreeEntryType.tree,
      orElse: () => throw const RepoSourceException(RepoErrorKind.notFound),
    );
    final listed = await _source.tree(
      repo,
      node.sha,
      recursive: false,
      prefix: '$dir/',
      cancel: cancel,
    );
    return _directories[dir] = listed.entries;
  }

  /// Number of files below [dir] when the whole tree is known.
  int? fileCount(String dir) {
    if (!complete) return null;
    final prefix = '$dir/';
    return _all
        .where((e) => e.type == TreeEntryType.blob && e.path.startsWith(prefix))
        .length;
  }

  List<FileInfo> classifiedFiles() => knownEntries
      .where((e) => e.type != TreeEntryType.tree)
      .map(classifyEntry)
      .toList();
}
