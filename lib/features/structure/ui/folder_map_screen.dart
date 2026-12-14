import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../projects/ui/project_screen.dart';
import '../../source/domain/language.dart';
import '../application/structure_providers.dart';
import '../domain/folder_map.dart';
import '../../source/ui/language_label.dart';

/// Folders of the stored version with file counts, sizes and languages.
/// Stored files open directly; others can be added to study.
class FolderMapScreen extends ConsumerStatefulWidget {
  const FolderMapScreen({super.key, required this.repoId});

  final int repoId;

  @override
  ConsumerState<FolderMapScreen> createState() => _FolderMapScreenState();
}

class _FolderMapScreenState extends ConsumerState<FolderMapScreen> {
  String _dir = '';

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final tree = ref.watch(projectTreeProvider(widget.repoId));
    return PopScope(
      canPop: _dir.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _dir = _parent(_dir));
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t.folderMap)),
        body: ReadableWidth(
          maxWidth: ReadableWidth.list,
          child: switch (tree) {
            AsyncData(value: final tree?) => _content(context, t, tree),
            AsyncData() ||
            AsyncError() => Center(child: Text(t.projectMissing)),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  static String _parent(String dir) {
    final i = dir.lastIndexOf('/');
    return i < 0 ? '' : dir.substring(0, i);
  }

  Widget _content(BuildContext context, Strings t, ProjectTree tree) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final node = tree.root.find(_dir) ?? tree.root;
    final repo = tree.repo;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            [
              '${repo.owner}/${repo.name}${_dir.isEmpty ? '' : '/$_dir'}',
              t.fileCount(node.fileCount),
              formatBytes(node.bytes, locale),
            ].join(' • '),
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (!tree.complete)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(t.folderMapPartial, style: theme.textTheme.bodySmall),
          ),
        if (_dir.isNotEmpty)
          ListTile(
            key: const ValueKey('folder-up'),
            leading: const Icon(Icons.arrow_upward),
            title: Text(t.parentDirectory),
            onTap: () => setState(() => _dir = _parent(_dir)),
          ),
        for (final d in node.sortedDirs)
          ListTile(
            key: ValueKey('dir-${d.path}'),
            leading: const Icon(Icons.folder_outlined),
            title: Text(d.name),
            subtitle: Text(
              [
                t.fileCount(d.fileCount),
                formatBytes(d.bytes, locale),
                ...d.topLanguages(),
              ].join(' • '),
            ),
            trailing: _StudiedBadge(count: _studiedBelow(tree, d)),
            onTap: () => setState(() => _dir = d.path),
          ),
        for (final f in node.sortedFiles) _fileTile(context, t, tree, f),
      ],
    );
  }

  int _studiedBelow(ProjectTree tree, FolderNode d) =>
      tree.studied.where((p) => p.startsWith('${d.path}/')).length;

  Widget _fileTile(
    BuildContext context,
    Strings t,
    ProjectTree tree,
    FolderFile f,
  ) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final language = detectLanguage(f.path);
    final available = tree.available.contains(f.path);
    final status = available ? t.availableOffline : t.notDownloaded;
    return ListTile(
      key: ValueKey('map-file-${f.path}'),
      // An available file has its status in the subtitle.
      leading: Icon(
        available ? Icons.offline_pin_outlined : Icons.description_outlined,
        semanticLabel: available ? null : status,
      ),
      title: Text(f.name),
      subtitle: Text(
        [
          languageLabel(t, language),
          if (f.size != null) formatBytes(f.size!, locale),
          if (available) status,
        ].join(' • '),
      ),
      trailing: available || tree.repo.builtIn
          ? null
          : IconButton(
              key: ValueKey('add-${f.path}'),
              tooltip: t.addToStudy,
              icon: const Icon(Icons.download_outlined),
              onPressed: () =>
                  openAddFiles(context, ref, tree.repo, preselect: f.path),
            ),
      onTap: available
          ? () => openStudyFile(context, ref, tree.repo, f.path)
          : null,
    );
  }
}

class _StudiedBadge extends StatelessWidget {
  const _StudiedBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    // A count of files, not a warning: no error red.
    return Semantics(
      label: Strings.of(context)!.studiedFilesBelow(count),
      excludeSemantics: true,
      child: Badge(
        backgroundColor: scheme.secondaryContainer,
        textColor: scheme.onSecondaryContainer,
        label: Text('$count'),
        child: const Icon(Icons.school_outlined),
      ),
    );
  }
}
