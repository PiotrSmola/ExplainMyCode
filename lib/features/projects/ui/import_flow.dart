import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/list_detail_layout.dart';
import '../../../l10n/strings.dart';
import '../../source/domain/source_text.dart';
import '../application/file_downloader.dart';
import '../application/providers.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import 'file_picker_screen.dart';
import 'messages.dart';
import 'project_screen.dart';

/// Download action shared by new and existing projects: stores the files and
/// opens the project. Problems with single files are listed afterwards.
///
/// Providers are read right away, because the screen that started the
/// download may be gone when it ends: a project beside the project list
/// closes when the window becomes too narrow for two panes.
DownloadAction importAction(WidgetRef ref, RepoMetadata metadata) {
  final importer = ref.read(importerProvider);
  final selection = ref.read(selectedProjectProvider.notifier);
  return (
    context,
    browser,
    files, {
    required cancel,
    required onProgress,
  }) async {
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await importer.importFiles(
        metadata: metadata,
        browser: browser,
        files: files,
        cancel: cancel,
        onProgress: onProgress,
      );
      final failed = result.outcome.files.where((f) => !f.ok).toList();
      final stopped = result.outcome.stoppedBy;
      if (!context.mounted) return;
      final notes = [
        if (stopped != null) errorText(context, stopped),
        for (final f in failed)
          t.filesSkipped('${f.file.path} (${notSavedReason(t, f)})'),
      ];
      if (result.savedCount == 0) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(notes.isEmpty ? t.nothingSaved : notes.join('\n')),
          ),
        );
        return;
      }
      openSavedProject(context, selection, metadata.id);
      if (notes.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(notes.join('\n'))));
      }
    } on Object catch (error) {
      // A cancelled download needs no message: the user stopped it.
      if (cancel.isCancelled || !context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(errorText(context, error))),
      );
    }
  };
}

/// Short reason why a downloaded file was not stored.
String notSavedReason(Strings t, DownloadedFile file) => switch (file) {
  DownloadedFile(problem: final problem?) => decodeProblemText(t, problem),
  DownloadedFile(error: RepoSourceException(kind: RepoErrorKind.tooLarge)) =>
    t.skipTooLarge,
  _ => t.downloadFailed,
};

String decodeProblemText(Strings t, DecodeProblem problem) => switch (problem) {
  DecodeProblem.empty => t.decodeEmpty,
  DecodeProblem.binary => t.decodeBinary,
  DecodeProblem.lfsPointer => t.decodeLfs,
  DecodeProblem.encoding => t.decodeEncoding,
};

/// Opens a saved project from a screen above the tabs. With room for two
/// panes it appears beside the project list; otherwise on its own screen
/// directly above the tabs.
void openSavedProject(
  BuildContext context,
  StateController<int?> selection,
  int repoId,
) {
  selection.state = repoId;
  final navigator = Navigator.of(context);
  if (ListDetailLayout.splits(context)) {
    navigator.popUntil((route) => route.isFirst);
    return;
  }
  navigator.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => ProjectScreen(repoId: repoId)),
    (route) => route.isFirst,
  );
}

/// Opens the picker for a new project on the latest commit.
void openPickerForNew(BuildContext context, WidgetRef ref, RepoMetadata m) {
  final download = importAction(ref, m);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          FilePickerScreen(repo: m.repoRef, metadata: m, onDownload: download),
    ),
  );
}
