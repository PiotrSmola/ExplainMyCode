import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../source/domain/file_filter.dart';
import '../application/providers.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import 'file_picker_screen.dart';
import 'import_flow.dart';
import 'messages.dart';

/// Shows metadata of a repository before anything else is downloaded.
class RepoPreviewScreen extends ConsumerWidget {
  const RepoPreviewScreen({
    super.key,
    required this.repo,
    this.pointedInside = false,
    this.linkedBlob,
  });

  final RepoRef repo;
  final bool pointedInside;

  /// See [RepoLinkAccepted.linkedBlob].
  final String? linkedBlob;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final metadata = ref.watch(repoMetadataProvider(repo));
    final loaded = switch (metadata) {
      AsyncData(:final value) => value,
      _ => null,
    };
    // A link to a file is understood once the default branch is known, and
    // only a new project offers the file list.
    String? linkedFile;
    if (loaded != null && ref.watch(projectProvider(loaded.id)).value == null) {
      linkedFile = _selectableLink(
        linkedFilePath(linkedBlob, loaded.defaultBranch),
      );
    }
    final notice = linkedFile != null
        ? t.linkedFileNotice(linkedFile)
        : pointedInside && (linkedBlob == null || loaded != null)
        ? t.deepLinkNotice
        : null;
    return Scaffold(
      appBar: AppBar(title: Text(repo.fullName)),
      body: ReadableWidth(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (notice != null) ...[
              NoticeCard(icon: Icons.info_outline, text: notice),
              const SizedBox(height: 12),
            ],
            switch (metadata) {
              AsyncData(:final value) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MetadataCard(metadata: value),
                  const SizedBox(height: 16),
                  _PreviewActions(metadata: value, preselect: linkedFile),
                ],
              ),
              // A retry keeps the old error until it ends, so the panel
              // shows it is busy instead of sending more requests.
              AsyncError(:final error) => ErrorPanel(
                message: errorText(context, error),
                busy: metadata.isLoading,
                onRetry: () {
                  if (ref.read(repoMetadataProvider(repo)).isLoading) return;
                  ref.invalidate(repoMetadataProvider(repo));
                },
              ),
              _ => LoadingPanel(label: t.loadingMetadata),
            },
          ],
        ),
      ),
    );
  }
}

class MetadataCard extends StatelessWidget {
  const MetadataCard({super.key, required this.metadata});

  final RepoMetadata metadata;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(metadata.owner, style: theme.textTheme.labelLarge),
            Text(metadata.name, style: theme.textTheme.headlineSmall),
            if (metadata.description case final description?
                when description.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(description),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.account_tree_outlined, size: 18),
                  label: Text(t.defaultBranch(metadata.defaultBranch)),
                ),
                if (metadata.language != null)
                  Chip(
                    avatar: const Icon(Icons.code, size: 18),
                    label: Text(metadata.language!),
                  ),
                if (metadata.archived)
                  Chip(
                    avatar: const Icon(Icons.archive_outlined, size: 18),
                    label: Text(t.archived),
                  ),
                if (metadata.fork)
                  Chip(
                    avatar: const Icon(Icons.call_split, size: 18),
                    label: Text(t.fork),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              metadata.licenseName == null
                  ? t.noLicense
                  : t.license(metadata.licenseName!),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoadingPanel extends StatelessWidget {
  const LoadingPanel({super.key, required this.label, this.onCancel});

  final String label;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(label, textAlign: TextAlign.center),
          if (onCancel != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onCancel,
              child: Text(Strings.of(context)!.cancel),
            ),
          ],
        ],
      ),
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({
    super.key,
    required this.message,
    this.onRetry,
    this.busy = false,
  });

  final String message;
  final VoidCallback? onRetry;

  /// A retry is running: the button waits with a progress indicator.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: scheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ],
            ),
            if (onRetry != null)
              Align(
                alignment: Alignment.centerRight,
                child: busy
                    ? TextButton.icon(
                        onPressed: null,
                        icon: const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        label: Text(Strings.of(context)!.retry),
                      )
                    : TextButton(
                        onPressed: onRetry,
                        child: Text(Strings.of(context)!.retry),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [path] when the file list may select it: not a file it skips by name,
/// such as a key or a lock file, nor one in a folder it hides at first.
String? _selectableLink(String? path) {
  if (path == null) return null;
  final info = classifyEntry(
    TreeEntry(path: path, type: TreeEntryType.blob, mode: '100644', sha: ''),
  );
  return info.selectable && info.groups.isEmpty ? path : null;
}

class _PreviewActions extends ConsumerWidget {
  const _PreviewActions({required this.metadata, this.preselect});

  final RepoMetadata metadata;

  /// The file the pasted link pointed to.
  final String? preselect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final saved = ref.watch(projectProvider(metadata.id)).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (saved != null) ...[
          FilledButton.icon(
            key: const ValueKey('open-saved'),
            icon: const Icon(Icons.folder_open),
            label: Text(t.openSavedProject),
            onPressed: () => openSavedProject(
              context,
              ref.read(selectedProjectProvider.notifier),
              metadata.id,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (saved == null)
          FilledButton.icon(
            key: const ValueKey('choose-files'),
            icon: const Icon(Icons.checklist),
            label: Text(t.chooseFiles),
            onPressed: () => _chooseFiles(context, ref),
          ),
      ],
    );
  }

  void _chooseFiles(BuildContext context, WidgetRef ref) {
    final path = preselect;
    if (path == null) {
      openPickerForNew(context, ref, metadata);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FilePickerScreen(
          repo: metadata.repoRef,
          metadata: metadata,
          onDownload: importAction(ref, metadata),
          preselect: path,
        ),
      ),
    );
  }
}
