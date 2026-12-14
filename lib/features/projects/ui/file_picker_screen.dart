import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/cancel.dart';
import '../../../core/format.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../source/domain/file_filter.dart';
import '../../source/domain/language.dart';
import '../application/providers.dart';
import '../application/tree_browser.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import 'messages.dart';
import 'repo_preview_screen.dart';
import '../../source/ui/language_label.dart';

/// How many files are downloaded in one go at the start.
const maxFilesPerDownload = 3;

/// How long Cancel ignores taps after it took the place of Download, longer
/// than the gap between the taps of a double tap.
const cancelDelay = Duration(milliseconds: 500);

/// Called with the chosen files once the user confirms the download.
/// [cancel] stops the download; [onProgress] follows the stored files.
typedef DownloadAction = Future<void> Function(
  BuildContext context,
  TreeBrowser browser,
  List<FileInfo> files, {
  required CancelToken cancel,
  required void Function(int done, int total) onProgress,
});

/// Lists files of the latest commit and lets the user pick a few of them.
class FilePickerScreen extends ConsumerStatefulWidget {
  const FilePickerScreen({
    super.key,
    required this.repo,
    required this.metadata,
    required this.onDownload,
    this.alreadyDownloaded = const {},
    this.head,
    this.preselect,
  });

  final RepoRef repo;
  final RepoMetadata metadata;
  final DownloadAction onDownload;

  /// Paths stored before; shown as already available.
  final Set<String> alreadyDownloaded;

  /// Version to browse. Without it the latest commit of the default branch
  /// is read.
  final RepoHead? head;

  /// Path to open and select instead of the suggestions.
  final String? preselect;

  @override
  ConsumerState<FilePickerScreen> createState() => _FilePickerScreenState();
}

class _FilePickerScreenState extends ConsumerState<FilePickerScreen> {
  final _cancel = CancelToken();
  TreeBrowser? _browser;
  Object? _error;
  bool _empty = false;
  bool _loadingDir = false;
  String _dir = '';

  /// Folder the picker opened with. Back goes up one level until here.
  String _home = '';

  /// The user changed the selection, so leaving asks first.
  bool _touched = false;
  List<TreeEntry> _entries = const [];
  final _selected = <String, FileInfo>{};
  List<FileInfo> _suggested = const [];
  final _shownGroups = <DirectoryGroup>{};

  /// Stops the running download; null when nothing is downloaded.
  CancelToken? _downloading;
  (int, int)? _progress;

  /// Runs while Cancel ignores taps, see [_cancelFromButton].
  Timer? _cancelReady;

  bool get _busy => _downloading != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancel.cancel();
    _downloading?.cancel();
    _cancelReady?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _browser = null;
      _empty = false;
    });
    final source = ref.read(repoSourceProvider);
    final browsers = ref.read(treeBrowsersProvider);
    try {
      final head =
          widget.head ??
          await source.head(
            widget.repo,
            branch: widget.metadata.defaultBranch,
            cancel: _cancel,
          );
      if (!mounted) return;
      if (head == null) {
        setState(() => _empty = true);
        return;
      }
      final browser = await browsers.open(widget.repo, head, cancel: _cancel);
      final entries = await browser.list('', cancel: _cancel);
      if (!mounted) return;
      final suggested = suggestFiles(
        browser.classifiedFiles().where(
          (f) => !widget.alreadyDownloaded.contains(f.path),
        ),
        count: maxFilesPerDownload,
      );
      setState(() {
        _browser = browser;
        _entries = entries;
        _suggested = suggested;
        _selected
          ..clear()
          ..addEntries(suggested.map((f) => MapEntry(f.path, f)));
      });
      final wanted = widget.preselect;
      if (wanted != null) {
        final slash = wanted.lastIndexOf('/');
        _home = slash < 0 ? '' : wanted.substring(0, slash);
        await _open(_home);
        if (!mounted) return;
        final match = browser
            .classifiedFiles()
            .where((f) => f.path == wanted)
            .firstOrNull;
        if (match != null && match.selectable) {
          setState(() {
            _selected
              ..clear()
              ..[wanted] = match;
          });
        } else {
          // The suggestions stay; the list says why the file is not chosen.
          final t = Strings.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                match == null
                    ? t.linkedFileMissing(wanted)
                    : t.linkedFileNotSelectable(
                        wanted,
                        _skipLabel(t, match.skip!),
                      ),
              ),
            ),
          );
        }
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _open(String dir) async {
    final browser = _browser!;
    setState(() => _loadingDir = !browser.isLoaded(dir));
    try {
      final entries = await browser.list(dir, cancel: _cancel);
      if (!mounted) return;
      setState(() {
        _dir = dir;
        _entries = entries;
        _loadingDir = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _loadingDir = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(context, error))));
    }
  }

  void _toggle(FileInfo file) {
    final t = Strings.of(context)!;
    setState(() {
      _touched = true;
      if (_selected.remove(file.path) != null) return;
      if (_selected.length >= maxFilesPerDownload) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(t.selectionLimit(maxFilesPerDownload))),
          );
        return;
      }
      _selected[file.path] = file;
    });
  }

  Future<void> _download() async {
    final files = _selected.values.toList();
    final cancel = CancelToken();
    setState(() {
      _downloading = cancel;
      _progress = (0, files.length);
    });
    _cancelReady?.cancel();
    _cancelReady = Timer(cancelDelay, () {});
    try {
      await widget.onDownload(
        context,
        _browser!,
        files,
        cancel: cancel,
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloading = null;
          _progress = null;
        });
      }
    }
  }

  void _cancelDownload() {
    final cancel = _downloading;
    if (cancel == null || cancel.isCancelled) return;
    setState(cancel.cancel);
  }

  /// Cancel takes the place of Download, so the second tap of a double tap
  /// would stop the download it just started. The button waits a moment;
  /// Back stops a download at any time.
  void _cancelFromButton() {
    if (_cancelReady?.isActive ?? false) return;
    _cancelDownload();
  }

  bool get _belowHome => _dir.isNotEmpty && _dir != _home;

  bool get _asksToLeave => _touched && _selected.isNotEmpty;

  /// Back stops a download, then goes up one folder at a time, and asks
  /// before chosen files are left behind.
  void _back() {
    if (_busy) {
      _cancelDownload();
    } else if (_belowHome) {
      if (!_loadingDir) _open(_parent(_dir));
    } else {
      _confirmLeave();
    }
  }

  Future<void> _confirmLeave() async {
    final t = Strings.of(context)!;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.leavePickerTitle),
        content: Text(t.leavePickerBody(_selected.length)),
        actions: [
          TextButton(
            key: const ValueKey('stay-in-picker'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.stay),
          ),
          TextButton(
            key: const ValueKey('leave-picker'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.leave),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final browser = _browser;
    final Widget body;
    if (_error != null) {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ErrorPanel(message: errorText(context, _error!), onRetry: _load),
        ],
      );
    } else if (_empty) {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [NoticeCard(icon: Icons.inbox_outlined, text: t.emptyRepo)],
      );
    } else if (browser == null) {
      body = LoadingPanel(
        label: t.loadingTree,
        onCancel: () => Navigator.of(context).maybePop(),
      );
    } else {
      body = _buildBrowser(context, browser);
    }

    return PopScope(
      canPop: !_busy && !_belowHome && !_asksToLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.chooseFiles),
          bottom: browser == null
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(24),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${widget.repo.fullName} • ${t.commitLabel(shortSha(browser.head.commitSha))}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
        ),
        body: ReadableWidth(maxWidth: ReadableWidth.list, child: body),
        bottomNavigationBar: browser == null
            ? null
            : _DownloadBar(
                count: _selected.length,
                progress: _progress,
                rateLimit: ref.read(repoSourceProvider).rateLimit,
                onPressed: _selected.isEmpty || _busy ? null : _download,
                onCancel: _downloading?.isCancelled ?? true
                    ? null
                    : _cancelFromButton,
              ),
      ),
    );
  }

  Widget _buildBrowser(BuildContext context, TreeBrowser browser) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final files = <FileInfo>[];
    final dirs = <TreeEntry>[];
    for (final e in _entries) {
      if (e.type == TreeEntryType.tree) {
        final groups = classifyEntry(
          TreeEntry(
            path: '${e.path}/x',
            type: TreeEntryType.blob,
            mode: '100644',
            sha: e.sha,
          ),
        ).groups;
        if (groups.difference(_shownGroups).isEmpty) dirs.add(e);
      } else {
        final info = classifyEntry(e);
        if (info.groups.difference(_shownGroups).isEmpty) files.add(info);
      }
    }
    dirs.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    files.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    final textFiles = browser.classifiedFiles().where((f) => f.selectable);

    return ListView(
      // Every folder starts at the top; going back up returns to the place
      // in the parent folder.
      key: PageStorageKey<String>('folder-$_dir'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (!browser.complete)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: NoticeCard(icon: Icons.account_tree, text: t.treePartial),
          ),
        if (browser.complete && textFiles.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: NoticeCard(icon: Icons.block, text: t.noTextFiles),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final group in DirectoryGroup.values)
                FilterChip(
                  label: Text(_groupLabel(t, group)),
                  selected: _shownGroups.contains(group),
                  onSelected: (on) => setState(
                    () => on
                        ? _shownGroups.add(group)
                        : _shownGroups.remove(group),
                  ),
                ),
            ],
          ),
        ),
        if (_suggested.isNotEmpty && _dir.isEmpty) ...[
          _SectionTitle(t.suggested),
          for (final f in _suggested) _fileTile(context, f, showPath: true),
          const Divider(),
        ],
        _SectionTitle(_dir.isEmpty ? t.rootDirectory : _dir),
        if (_dir.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.arrow_upward),
            title: Text(t.parentDirectory),
            onTap: () => _open(_parent(_dir)),
          ),
        if (_loadingDir) const LinearProgressIndicator(),
        for (final d in dirs)
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(d.name),
            subtitle: browser.fileCount(d.path) == null
                ? null
                : Text(t.fileCount(browser.fileCount(d.path)!)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _loadingDir ? null : () => _open(d.path),
          ),
        for (final f in files) _fileTile(context, f),
        if (dirs.isEmpty && files.isEmpty && !_loadingDir)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(t.directoryEmpty, style: theme.textTheme.bodyMedium),
          ),
      ],
    );
  }

  Widget _fileTile(BuildContext context, FileInfo f, {bool showPath = false}) {
    final t = Strings.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final stored = widget.alreadyDownloaded.contains(f.path);
    final details = [
      languageLabel(t, f.language),
      if (f.entry.size != null) formatBytes(f.size, locale),
      if (f.skip != null) _skipLabel(t, f.skip!),
      if (stored) t.alreadyStored,
    ].join(' • ');
    return CheckboxListTile(
      key: ValueKey('file-${f.path}'),
      value: stored || _selected.containsKey(f.path),
      onChanged: f.selectable && !stored ? (_) => _toggle(f) : null,
      secondary: Icon(_categoryIcon(f.language.category)),
      title: Text(showPath ? f.path : f.entry.name),
      subtitle: Text(details),
      controlAffinity: ListTileControlAffinity.trailing,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _DownloadBar extends StatelessWidget {
  const _DownloadBar({
    required this.count,
    required this.progress,
    required this.rateLimit,
    required this.onPressed,
    required this.onCancel,
  });

  final int count;

  /// Stored and chosen files while a download runs.
  final (int, int)? progress;
  final RateLimitStatus? rateLimit;
  final VoidCallback? onPressed;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final limit = rateLimit;
    return Material(
      elevation: 3,
      child: ReadableWidth(
        maxWidth: ReadableWidth.list,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (progress case (final done, final total)) ...[
                      Text(t.downloadProgress(done, total)),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: total == 0 ? null : done / total,
                      ),
                    ] else
                      Text(t.selectedCount(count, maxFilesPerDownload)),
                    if (limit != null)
                      Text(
                        t.requestsLeft(
                          limit.remaining,
                          limit.limit,
                          formatClock(context, limit.resetAt),
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (progress != null)
                OutlinedButton(
                  key: const ValueKey('cancel-download'),
                  onPressed: onCancel,
                  child: Text(t.cancel),
                )
              else
                FilledButton.icon(
                  key: const ValueKey('download'),
                  onPressed: onPressed,
                  icon: const Icon(Icons.download),
                  label: Text(t.downloadFiles(count)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _parent(String dir) =>
    dir.contains('/') ? dir.substring(0, dir.lastIndexOf('/')) : '';

IconData _categoryIcon(FileCategory category) => switch (category) {
  FileCategory.code => Icons.code,
  FileCategory.docs => Icons.article_outlined,
  FileCategory.config => Icons.tune,
  FileCategory.text => Icons.description_outlined,
};

String _groupLabel(Strings t, DirectoryGroup group) => switch (group) {
  DirectoryGroup.tests => t.filterTests,
  DirectoryGroup.vendor => t.filterVendor,
  DirectoryGroup.build => t.filterBuild,
  DirectoryGroup.generated => t.filterGenerated,
};

String _skipLabel(Strings t, SkipReason reason) => switch (reason) {
  SkipReason.symlink => t.skipSymlink,
  SkipReason.submodule => t.skipSubmodule,
  SkipReason.binary => t.skipBinary,
  SkipReason.minified => t.skipMinified,
  SkipReason.lockfile => t.skipLockfile,
  SkipReason.secret => t.skipSecret,
  SkipReason.generated => t.skipGenerated,
  SkipReason.tooLarge => t.skipTooLarge,
  SkipReason.empty => t.skipEmpty,
};
