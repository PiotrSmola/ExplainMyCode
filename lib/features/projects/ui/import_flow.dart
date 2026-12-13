import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/repo_models.dart';
import 'file_picker_screen.dart';
import 'messages.dart';
import 'project_screen.dart';

/// Download action shared by new and existing projects: stores the files and
/// opens the project. Problems with single files are listed afterwards.
DownloadAction importAction(WidgetRef ref, RepoMetadata metadata) {
  return (context, browser, files) async {
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final result = await ref
          .read(importerProvider)
          .importFiles(metadata: metadata, browser: browser, files: files);
      final failed = result.outcome.files.where((f) => !f.ok).toList();
      final stopped = result.outcome.stoppedBy;
      if (!context.mounted) return;
      final notes = [
        if (stopped != null) errorText(context, stopped),
        if (failed.isNotEmpty)
          t.filesSkipped(failed.map((f) => f.file.path).join(', ')),
      ];
      if (result.savedCount == 0) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(notes.isEmpty ? t.nothingSaved : notes.join('\n')),
          ),
        );
        return;
      }
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => ProjectScreen(repoId: metadata.id),
        ),
        (route) => route.isFirst,
      );
      if (notes.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(notes.join('\n'))));
      }
    } on Object catch (error) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(errorText(context, error))),
      );
    }
  };
}

/// Opens the picker for a new project on the latest commit.
void openPickerForNew(BuildContext context, WidgetRef ref, RepoMetadata m) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FilePickerScreen(
        repo: m.repoRef,
        metadata: m,
        onDownload: importAction(ref, m),
      ),
    ),
  );
}
