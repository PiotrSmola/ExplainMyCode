import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import '../application/file_downloader.dart';
import 'downloaded_files_screen.dart';
import 'file_picker_screen.dart';
import 'messages.dart';

/// Shows metadata of a repository before anything else is downloaded.
class RepoPreviewScreen extends ConsumerWidget {
  const RepoPreviewScreen({
    super.key,
    required this.repo,
    this.pointedInside = false,
  });

  final RepoRef repo;
  final bool pointedInside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final metadata = ref.watch(repoMetadataProvider(repo));
    return Scaffold(
      appBar: AppBar(title: Text(repo.fullName)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (pointedInside) ...[
                  NoticeCard(icon: Icons.info_outline, text: t.deepLinkNotice),
                  const SizedBox(height: 12),
                ],
                switch (metadata) {
                  AsyncData(:final value) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MetadataCard(metadata: value),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('choose-files'),
                        icon: const Icon(Icons.checklist),
                        label: Text(t.chooseFiles),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => FilePickerScreen(
                              repo: repo,
                              metadata: value,
                              onDownload: (context, browser, files) async {
                                final outcome = await downloadFiles(
                                  ref.read(repoSourceProvider),
                                  repo,
                                  files,
                                );
                                if (!context.mounted) return;
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DownloadedFilesScreen(
                                      repo: repo,
                                      head: browser.head,
                                      outcome: outcome,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  AsyncError(:final error) => ErrorPanel(
                    message: errorText(context, error),
                    onRetry: () => ref.invalidate(repoMetadataProvider(repo)),
                  ),
                  _ => LoadingPanel(label: t.loadingMetadata),
                },
              ],
            ),
          ),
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
  const ErrorPanel({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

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
                child: TextButton(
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
