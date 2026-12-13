import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/documents.dart';
import '../../../l10n/strings.dart';
import '../application/providers.dart';
import '../domain/export_data.dart';

MarkdownLabels markdownLabels(Strings t) => MarkdownLabels(
  title: t.exportFileTitle,
  exported: t.exportFileDate,
  note: t.exportFileNote,
  reviews: t.exportFileReviews,
  due: t.exportFileDue,
  project: t.exportFileProject,
  lines: t.lineRange,
);

/// Saves a copy of the user's own notes and ratings, without code.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  var _options = const ExportOptions();
  var _busy = false;

  Future<void> _export({required bool json}) async {
    final t = Strings.of(context)!;
    setState(() => _busy = true);
    final data = await ref.read(exportRepositoryProvider).collect(_options);
    final day = data.exportedAtUtc.toIso8601String().substring(0, 10);
    final result = await ref
        .read(documentSaverProvider)
        .save(
          fileName: 'explainmycode-notes-$day.${json ? 'json' : 'md'}',
          mimeType: json ? 'application/json' : 'text/markdown',
          text: json
              ? data.toJsonText()
              : exportMarkdown(data, markdownLabels(t)),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    final message = switch (result) {
      SaveResult.saved => t.exportSaved,
      SaveResult.cancelled => t.exportCancelled,
      SaveResult.failed => t.exportFailed,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final preview = ref.watch(exportPreviewProvider(_options)).value;
    final canExport =
        !_busy && !_options.isEmpty && preview != null && !preview.isEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(t.exportTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(t.exportIntro),
                ),
                SwitchListTile(
                  key: const ValueKey('export-notes'),
                  title: Text(t.exportNotes),
                  value: _options.notes,
                  onChanged: (v) =>
                      setState(() => _options = _options.copyWith(notes: v)),
                ),
                SwitchListTile(
                  key: const ValueKey('export-ratings'),
                  title: Text(t.exportRatings),
                  subtitle: Text(t.exportRatingsHint),
                  value: _options.ratings,
                  onChanged: (v) =>
                      setState(() => _options = _options.copyWith(ratings: v)),
                ),
                SwitchListTile(
                  key: const ValueKey('export-refs'),
                  title: Text(t.exportRefs),
                  subtitle: Text(t.exportRefsHint),
                  value: _options.sourceRefs,
                  onChanged: (v) => setState(
                    () => _options = _options.copyWith(sourceRefs: v),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.block),
                  title: Text(t.exportNeverTitle),
                  subtitle: Text(t.exportNever),
                ),
                if (_options.notes)
                  Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    color: theme.colorScheme.secondaryContainer,
                    child: ListTile(
                      leading: Icon(
                        Icons.info_outline,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                      title: Text(
                        t.exportQuoteWarning,
                        style: TextStyle(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      key: const ValueKey('export-summary'),
                      preview == null
                          ? ''
                          : _options.isEmpty
                          ? t.exportChooseSomething
                          : preview.isEmpty
                          ? t.exportNothing
                          : t.exportSummary(
                              preview.cardCount,
                              preview.noteCount,
                            ),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('export-markdown'),
                        icon: const Icon(Icons.description_outlined),
                        label: Text(t.exportMarkdown),
                        onPressed: canExport
                            ? () => _export(json: false)
                            : null,
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('export-json'),
                        icon: const Icon(Icons.data_object),
                        label: Text(t.exportJson),
                        onPressed: canExport ? () => _export(json: true) : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
