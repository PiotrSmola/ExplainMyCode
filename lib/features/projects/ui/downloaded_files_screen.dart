import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../l10n/strings.dart';
import '../../source/domain/source_text.dart';
import '../../source/ui/source_viewer_screen.dart';
import '../application/file_downloader.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import 'messages.dart';
import 'repo_preview_screen.dart';

/// Result of a download before files are stored locally.
class DownloadedFilesScreen extends StatelessWidget {
  const DownloadedFilesScreen({
    super.key,
    required this.repo,
    required this.head,
    required this.outcome,
  });

  final RepoRef repo;
  final RepoHead head;
  final DownloadOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(t.downloadedTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(8),
          children: [
            if (outcome.stoppedBy != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: ErrorPanel(
                  message: errorText(context, outcome.stoppedBy!),
                ),
              ),
            for (final file in outcome.files)
              ListTile(
                leading: Icon(
                  file.ok ? Icons.check_circle_outline : Icons.block,
                ),
                title: Text(file.file.path),
                subtitle: Text(
                  file.ok
                      ? t.lineCount(splitLines(file.text!.text).length)
                      : decodeProblemText(t, file.problem) ??
                            errorText(context, file.error!),
                ),
                onTap: !file.ok
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SourceViewerScreen(
                            title: file.file.entry.name,
                            subtitle:
                                '${repo.fullName} • ${shortSha(head.commitSha)}',
                            lines: splitLines(file.text!.text),
                          ),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

String? decodeProblemText(Strings t, DecodeProblem? problem) =>
    switch (problem) {
      null => null,
      DecodeProblem.empty => t.decodeEmpty,
      DecodeProblem.binary => t.decodeBinary,
      DecodeProblem.lfsPointer => t.decodeLfs,
      DecodeProblem.encoding => t.decodeEncoding,
    };
