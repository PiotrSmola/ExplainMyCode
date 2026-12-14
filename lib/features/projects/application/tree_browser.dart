import '../../../core/cancel.dart';
import '../../source/domain/file_filter.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';

/// Lists the files of one commit. Uses the recursive tree when GitHub
/// returns it whole, otherwise reads single directories on demand.
///
/// Results that depend on the whole tree are computed once per load or
/// listed directory and kept, because the file picker asks for them on
/// every rebuild.
class TreeBrowser {
  TreeBrowser(this._source, this.repo, this.head);

  final RepoSource _source;
  final RepoRef repo;
  final RepoHead head;

  /// True when every file of the commit is known.
  bool complete = false;

  final _directories = <String, List<TreeEntry>>{};
  List<TreeEntry> _all = const [];

  /// Classified files of each listed directory of a partial tree.
  final _classifiedDirectories = <String, List<FileInfo>>{};
  List<TreeEntry>? _known;
  List<FileInfo>? _classified;

  /// Direct children of every folder of a complete tree.
  Map<String, List<TreeEntry>>? _children;

  /// Number of files below every folder of a complete tree.
  Map<String, int>? _fileCounts;

  /// Every file entry seen so far.
  List<TreeEntry> get knownEntries => _known ??= complete
      ? _all
      : _directories.values.expand((e) => e).toList();

  Future<void> load({CancelToken? cancel}) async {
    final tree = await _source.tree(repo, head.treeSha, cancel: cancel);
    if (!tree.truncated) {
      _reset(complete: true, all: tree.entries);
      return;
    }
    final root = await _source.tree(
      repo,
      head.treeSha,
      recursive: false,
      cancel: cancel,
    );
    _reset(complete: false);
    _directories[''] = root.entries;
  }

  void _reset({required bool complete, List<TreeEntry> all = const []}) {
    this.complete = complete;
    _all = all;
    _directories.clear();
    _classifiedDirectories.clear();
    _children = null;
    _fileCounts = null;
    _changed();
  }

  /// Forgets results that depend on the set of known entries.
  void _changed() {
    _known = null;
    _classified = null;
  }

  bool isLoaded(String dir) => complete || _directories.containsKey(dir);

  /// Direct children of [dir] ('' for the root).
  Future<List<TreeEntry>> list(String dir, {CancelToken? cancel}) async {
    if (complete) return [...?(_children ??= _indexChildren())[dir]];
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
    _directories[dir] = listed.entries;
    _changed();
    return listed.entries;
  }

  Map<String, List<TreeEntry>> _indexChildren() {
    final children = <String, List<TreeEntry>>{};
    for (final e in _all) {
      final slash = e.path.lastIndexOf('/');
      final parent = slash < 0 ? '' : e.path.substring(0, slash);
      (children[parent] ??= []).add(e);
    }
    return children;
  }

  /// Number of files below [dir] when the whole tree is known.
  int? fileCount(String dir) {
    if (!complete) return null;
    return (_fileCounts ??= _countFiles())[dir] ?? 0;
  }

  Map<String, int> _countFiles() {
    final counts = <String, int>{};
    for (final e in _all) {
      if (e.type != TreeEntryType.blob) continue;
      final path = e.path;
      for (var i = path.indexOf('/'); i >= 0; i = path.indexOf('/', i + 1)) {
        final dir = path.substring(0, i);
        counts[dir] = (counts[dir] ?? 0) + 1;
      }
    }
    return counts;
  }

  List<FileInfo> classifiedFiles() => _classified ??= complete
      ? _classify(_all)
      : [
          for (final MapEntry(key: dir, value: entries) in _directories.entries)
            ...(_classifiedDirectories[dir] ??= _classify(entries)),
        ];

  static List<FileInfo> _classify(List<TreeEntry> entries) => [
    for (final e in entries)
      if (e.type != TreeEntryType.tree) classifyEntry(e),
  ];
}

/// File lists of the last few versions, so that choosing files again for
/// the same version reads nothing twice: not the tree, not the folders
/// opened before, and not a recursive tree that was already too large.
class TreeBrowsers {
  TreeBrowsers(this._source);

  final RepoSource _source;
  final _browsers = <String, TreeBrowser>{};

  static const _kept = 2;

  Future<TreeBrowser> open(
    RepoRef repo,
    RepoHead head, {
    CancelToken? cancel,
  }) async {
    final key = '${repo.fullName.toLowerCase()}@${head.commitSha}';
    // Most recently used last.
    final known = _browsers.remove(key);
    if (known != null) return _browsers[key] = known;
    final browser = TreeBrowser(_source, repo, head);
    await browser.load(cancel: cancel);
    _browsers[key] = browser;
    while (_browsers.length > _kept) {
      _browsers.remove(_browsers.keys.first);
    }
    return browser;
  }
}
