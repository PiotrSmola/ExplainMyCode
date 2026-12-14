import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database.dart';
import '../../../core/format.dart';
import '../../../core/layout/readable_width.dart';
import '../../../core/widgets/destructive.dart';
import '../../../l10n/strings.dart';
import '../../source/domain/language.dart';
import '../../source/domain/source_text.dart';
import '../../source/ui/source_viewer_screen.dart';
import '../application/providers.dart';
import '../data/library_repository.dart';
import '../domain/repo_models.dart';
import '../../study/application/providers.dart';
import '../../study/ui/project_study_panel.dart';
import 'file_picker_screen.dart';
import 'import_flow.dart';
import 'messages.dart';
import '../../interview/application/providers.dart';
import '../../changes/ui/changes_screen.dart';
import '../../structure/ui/import_graph_screen.dart';
import '../../structure/ui/folder_map_screen.dart';
import '../../source/ui/language_label.dart';

class ProjectScreen extends ConsumerWidget {
  const ProjectScreen({super.key, required this.repoId});

  final int repoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final project = ref.watch(projectProvider(repoId));
    final repo = project.value;
    if (project.isLoading && repo == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (repo == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(t.projectMissing)),
      );
    }
    final files = ref.watch(studyFilesProvider(repoId)).value ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: Text(repo.name),
        actions: [
          IconButton(
            key: const ValueKey('folder-map'),
            tooltip: t.folderMap,
            icon: const Icon(Icons.account_tree_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FolderMapScreen(repoId: repo.repoId),
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('project-menu'),
            onSelected: (value) => switch (value) {
              'update' => checkForUpdates(context, ref, repo),
              'compare' => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ChangesScreen(repoId: repo.repoId, to: repo.activeCommit),
                ),
              ),
              _ => _confirmDelete(context, ref, repo),
            },
            itemBuilder: (context) => [
              if (!repo.builtIn)
                PopupMenuItem(
                  key: const ValueKey('check-updates'),
                  value: 'update',
                  child: Text(t.checkForUpdates),
                ),
              if (!repo.builtIn)
                PopupMenuItem(
                  key: const ValueKey('compare-versions'),
                  value: 'compare',
                  child: Text(t.compareVersions),
                ),
              PopupMenuItem(value: 'delete', child: Text(t.deleteProject)),
            ],
          ),
        ],
      ),
      floatingActionButton: repo.builtIn
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('add-files'),
              icon: const Icon(Icons.add),
              label: Text(t.addFiles),
              onPressed: () => openAddFiles(context, ref, repo),
            ),
      body: ReadableWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            _ProjectHeader(repo: repo),
            ProjectStudyPanel(repo: repo),
            const SizedBox(height: 16),
            Text(t.studyFiles, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            if (files.isEmpty) Text(t.noStudyFiles),
            for (final file in files)
              _StudyFileTile(
                // A download or language change in progress stays with its
                // file when the list changes.
                key: ValueKey(file.path),
                repo: repo,
                file: file,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Repository repo,
  ) async {
    final t = Strings.of(context)!;
    final navigator = Navigator.of(context);
    // The messenger of the app: a project beside the list has its own, which
    // closes together with the project.
    final messenger = ScaffoldMessenger.of(navigator.context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.deleteProjectTitle(repo.name)),
        content: Text(t.deleteProjectBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.cancel),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete'),
            style: destructiveButtonStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final library = ref.read(libraryProvider);
    final cleaner = ref.read(recordingCleanerProvider);
    final sessions = ref.read(sessionRepositoryProvider);
    final selection = ref.read(selectedProjectProvider.notifier);
    final recordings = await library.deleteProject(repo.repoId);
    // A session started from the study tab mixes projects: it loses the
    // deleted cards, and ends when none are left.
    await sessions.dropUnstudyableCards();
    // A project shown beside the project list closes with it.
    if (selection.state == repo.repoId) selection.state = null;
    await cleaner(recordings);
    navigator.popUntil((route) => route.isFirst);
    messenger.showSnackBar(
      SnackBar(content: Text(t.projectDeleted(repo.name))),
    );
  }
}

/// Removes recording files after their rows are gone.
final recordingCleanerProvider =
    Provider<Future<void> Function(List<String> relPaths)>(
      (ref) => ref.watch(recordingStoreProvider).deleteFiles,
    );

class _ProjectHeader extends ConsumerWidget {
  const _ProjectHeader({required this.repo});

  final Repository repo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final active = repo.activeCommit;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(repo.owner, style: theme.textTheme.labelLarge),
            Text(repo.name, style: theme.textTheme.headlineSmall),
            if (repo.description case final d? when d.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(repo.builtIn ? t.exampleDescription : d),
            ],
            const SizedBox(height: 8),
            if (active != null)
              FutureBuilder(
                future: ref.read(libraryProvider).snapshot(repo.repoId, active),
                builder: (context, snap) {
                  final s = snap.data;
                  final when = s == null
                      ? ''
                      : DateFormat.yMMMd(locale)
                            .add_Hm()
                            .format(s.fetchedAtUtc.toLocal());
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.snapshotLine(
                          shortSha(active),
                          repo.defaultBranch,
                          when,
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (s != null && !s.completeScope)
                        Text(t.partialScope, style: theme.textTheme.bodySmall),
                    ],
                  );
                },
              ),
            Text(
              repo.builtIn
                  ? t.builtInExampleNote
                  : repo.licenseName == null
                  ? t.noLicense
                  : t.license(repo.licenseName!),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StudyFileTile extends ConsumerStatefulWidget {
  const _StudyFileTile({super.key, required this.repo, required this.file});

  final Repository repo;
  final StudyFileView file;

  @override
  ConsumerState<_StudyFileTile> createState() => _StudyFileTileState();
}

class _StudyFileTileState extends ConsumerState<_StudyFileTile> {
  bool _downloading = false;

  /// Cards are made again after the language of the file changed.
  bool _syncing = false;

  /// Text removed by the offline data limit can be downloaded again.
  bool get _evicted {
    final file = widget.file;
    return file.blobSha != null && !file.available && !file.setAside;
  }

  Future<void> _downloadAgain() async {
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final importer = ref.read(importerProvider);
    final repo = widget.repo;
    final file = widget.file;
    final commit = repo.activeCommit;
    if (commit == null || _downloading) return;
    setState(() => _downloading = true);
    try {
      final problem = await importer.restoreFile(
        repoId: repo.repoId,
        repo: metadataFromRow(repo).repoRef,
        commitSha: commit,
        path: file.path,
        blobSha: file.blobSha!,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            problem == null
                ? t.fileDownloadedAgain(file.path)
                : t.filesSkipped(
                    '${file.path} (${decodeProblemText(t, problem)})',
                  ),
          ),
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(errorText(context, error))),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final repo = widget.repo;
    final file = widget.file;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final language = file.languageOverride != null
        ? languageById(file.languageOverride!)
        : detectLanguage(file.path);
    final status = file.blobSha == null
        ? t.fileMissingInVersion
        : file.available
        ? t.availableOffline
        : file.setAside
        ? t.fileSetAside
        : t.notDownloaded;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      // The status is in the subtitle; the icon only shows it.
      leading: _downloading || _syncing
          ? const SizedBox.square(
              dimension: 24,
              child: Padding(
                padding: EdgeInsets.all(2),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Icon(
              file.available
                  ? Icons.offline_pin_outlined
                  : _evicted
                  ? Icons.cloud_download_outlined
                  : Icons.cloud_off_outlined,
            ),
      title: Text(file.path),
      subtitle: Text(
        [
          languageLabel(t, language),
          if (file.size != null) formatBytes(file.size!, locale),
          status,
          if (_evicted) t.tapToDownloadAgain,
          if (file.pinned) t.pinned,
        ].join(' • '),
      ),
      onTap: file.available
          ? () => openStudyFile(context, ref, repo, file.path)
          : _evicted && !_downloading
          ? _downloadAgain
          : null,
      trailing: PopupMenuButton<String>(
        tooltip: t.moreActions,
        onSelected: (value) async {
          final library = ref.read(libraryProvider);
          final cards = ref.read(cardRepositoryProvider);
          final sessions = ref.read(sessionRepositoryProvider);
          switch (value) {
            case 'download':
              await _downloadAgain();
            case 'pin':
              await library.setPinned(repo.repoId, file.path, !file.pinned);
            case 'remove':
              await library.removeStudyFile(repo.repoId, file.path);
              // Unfinished sessions lose the removed cards.
              await sessions.dropUnstudyableCards();
            case 'language':
              if (!context.mounted) return;
              final chosen = await showDialog<String>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: Text(t.chooseLanguage),
                  children: [
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, ''),
                      child: Text(
                        t.detectAutomatically(
                          languageLabel(t, detectLanguage(file.path)),
                        ),
                      ),
                    ),
                    for (final l in languages)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, l.id),
                        child: Text(languageLabel(t, l)),
                      ),
                  ],
                ),
              );
              if (chosen == null || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              final label = languageLabel(
                t,
                chosen.isEmpty
                    ? detectLanguage(file.path)
                    : languageById(chosen),
              );
              setState(() => _syncing = true);
              try {
                await library.setLanguageOverride(
                  repo.repoId,
                  file.path,
                  chosen.isEmpty ? null : chosen,
                );
                await cards.syncProject(repo.repoId);
                // Cards of the old language are archived.
                await sessions.dropUnstudyableCards();
                messenger.showSnackBar(
                  SnackBar(content: Text(t.languageSet(label, file.path))),
                );
              } on Object {
                messenger.showSnackBar(
                  SnackBar(content: Text(t.errorUnexpected)),
                );
              } finally {
                if (mounted) setState(() => _syncing = false);
              }
          }
        },
        itemBuilder: (context) => [
          if (_evicted)
            PopupMenuItem(
              value: 'download',
              enabled: !_downloading,
              child: Text(t.downloadAgain),
            ),
          PopupMenuItem(
            value: 'pin',
            child: Text(file.pinned ? t.unpinFile : t.pinFile),
          ),
          PopupMenuItem(value: 'language', child: Text(t.changeLanguage)),
          PopupMenuItem(value: 'remove', child: Text(t.removeFile)),
        ],
      ),
    );
  }
}

/// Opens the file picker on the stored version of [repo].
Future<void> openAddFiles(
  BuildContext context,
  WidgetRef ref,
  Repository repo, {
  String? preselect,
}) async {
  final library = ref.read(libraryProvider);
  final files = await library.studyFiles(repo.repoId);
  final active = repo.activeCommit;
  final snapshot = active == null
      ? null
      : await library.snapshot(repo.repoId, active);
  if (!context.mounted) return;
  final metadata = metadataFromRow(repo);
  final download = importAction(ref, metadata);
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FilePickerScreen(
        repo: metadata.repoRef,
        metadata: metadata,
        head: snapshot == null
            ? null
            : RepoHead(
                commitSha: snapshot.commitSha,
                treeSha: snapshot.treeSha,
              ),
        alreadyDownloaded: {for (final f in files) f.path},
        onDownload: download,
        preselect: preselect,
      ),
    ),
  );
}

/// Opens a stored file with actions for cards and dependencies.
Future<void> openStudyFile(
  BuildContext context,
  WidgetRef ref,
  Repository repo,
  String path, {
  int? line,
}) async {
  final library = ref.read(libraryProvider);
  // Read now: the screen that opened the file may close before cards are
  // made, like a project beside the list when the window narrows.
  final cards = ref.read(cardRepositoryProvider);
  final commit = repo.activeCommit;
  if (commit == null) return;
  final entries = await library.entries(repo.repoId, commit);
  final blob = entries.where((e) => e.path == path).firstOrNull?.blobSha;
  final text = blob == null
      ? null
      : await library.sourceText(repo.repoId, blob);
  if (text == null || !context.mounted) return;
  final t = Strings.of(context)!;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SourceViewerScreen(
        title: path.split('/').last,
        subtitle: '${repo.owner}/${repo.name} • ${shortSha(commit)}',
        lines: splitLines(text),
        initialLine: line,
        highlight: line == null ? null : (line, line),
        actions: [
          // The viewer's own context: the screen that opened the file may
          // be gone by now, like a project beside the list after rotation.
          Builder(
            builder: (viewerContext) => IconButton(
              key: const ValueKey('show-imports'),
              tooltip: t.dependencies,
              icon: const Icon(Icons.account_tree_outlined),
              onPressed: () => Navigator.of(viewerContext).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ImportGraphScreen(repoId: repo.repoId, path: path),
                ),
              ),
            ),
          ),
        ],
        onCreateCards: (start, end) => cards.addManualCards(
          repoId: repo.repoId,
          path: path,
          startLine: start,
          endLine: end,
        ),
      ),
    ),
  );
}
