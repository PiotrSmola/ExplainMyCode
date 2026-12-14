import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/cancel.dart';
import '../../../core/db/database.dart';
import '../../../core/format.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../projects/ui/messages.dart';
import '../../settings/settings.dart';
import '../application/project_updater.dart';
import '../application/providers.dart';
import '../domain/line_diff.dart';
import '../../source/domain/tabs.dart';
import '../../source/ui/code_view.dart';

/// Checks for a newer version and reports what happened.
Future<void> checkForUpdates(
  BuildContext context,
  WidgetRef ref,
  Repository repo,
) async {
  final t = Strings.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final updater = ref.read(updaterProvider);
  final cancel = CancelToken();
  var open = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      // Back stops the check like Cancel does.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) cancel.cancel();
      },
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(t.checkingUpdates)),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('cancel-update'),
            onPressed: () {
              cancel.cancel();
              Navigator.pop(context);
            },
            child: Text(t.cancel),
          ),
        ],
      ),
    ),
  ).whenComplete(() => open = false);
  void close() {
    if (open && !cancel.isCancelled) navigator.pop();
  }

  try {
    final result = await updater.update(repo.repoId, cancel: cancel);
    close();
    if (!context.mounted) return;
    switch (result.state) {
      case UpdateState.upToDate:
        messenger.showSnackBar(SnackBar(content: Text(t.upToDate)));
      case UpdateState.updated:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              [
                t.updatedTo(
                  shortSha(result.toCommit!),
                  result.changedFiles,
                  result.changeCards,
                ),
                if (result.unstudyableFiles > 0)
                  t.updateUnstudyable(result.unstudyableFiles),
              ].join('\n'),
            ),
            action: result.fromCommit == null
                ? null
                : SnackBarAction(
                    label: t.showChanges,
                    onPressed: () => navigator.push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChangesScreen(
                          repoId: repo.repoId,
                          from: result.fromCommit,
                          to: result.toCommit,
                        ),
                      ),
                    ),
                  ),
          ),
        );
      case UpdateState.partial:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              [
                t.updatePartial(result.missingFiles),
                if (result.stoppedBy != null)
                  errorText(context, result.stoppedBy!),
              ].join('\n'),
            ),
          ),
        );
      case UpdateState.otherRepository:
        messenger.showSnackBar(
          SnackBar(content: Text(t.updateOtherRepository)),
        );
    }
  } on Object catch (error) {
    close();
    // A cancelled check needs no message: the user stopped it.
    if (cancel.isCancelled || !context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(errorText(context, error))));
  }
}

/// Compares studied files between two stored versions: by default [to] is
/// the newest one and [from] the one stored before it. Pass the active
/// version as [to]: an update that did not finish stores a newer version
/// without switching to it.
class ChangesScreen extends ConsumerStatefulWidget {
  const ChangesScreen({super.key, required this.repoId, this.from, this.to});

  final int repoId;
  final String? from;
  final String? to;

  @override
  ConsumerState<ChangesScreen> createState() => _ChangesScreenState();
}

class _ChangesScreenState extends ConsumerState<ChangesScreen> {
  String? _from;
  String? _to;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final snapshots = ref.watch(snapshotsProvider(widget.repoId));
    return Scaffold(
      appBar: AppBar(title: Text(t.compareVersions)),
      body: ReadableWidth(
        child: switch (snapshots) {
          AsyncData(:final value) when value.length < 2 => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(t.oneVersionOnly),
          ),
          AsyncData(:final value) => _body(context, t, value),
          AsyncError() => Center(child: Text(t.errorUnexpected)),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _body(BuildContext context, Strings t, List<Snapshot> snapshots) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    String label(Snapshot s) => [
      shortSha(s.commitSha),
      DateFormat.yMMMd(locale)
          .format((s.committedAtUtc ?? s.fetchedAtUtc).toLocal()),
      if (s.message != null) s.message!.split('\n').first,
    ].join(' • ');
    final shas = [for (final s in snapshots) s.commitSha];
    var to = shas.contains(widget.to) ? widget.to! : shas[0];
    var from = shas.contains(widget.from) ? widget.from : null;
    if (from == null) {
      final i = shas.indexOf(to);
      if (i + 1 < shas.length) {
        from = shas[i + 1];
      } else {
        // Nothing was stored before the oldest version: it is compared with
        // the one stored after it.
        (from, to) = (to, shas[i - 1]);
      }
    }
    to = _to ?? to;
    from = _from ?? from;

    Widget picker(
      String title,
      String value,
      ValueChanged<String> onChanged,
      Key key,
    ) => DropdownButtonFormField<String>(
      key: key,
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: title),
      items: [
        for (final s in snapshots)
          DropdownMenuItem(
            value: s.commitSha,
            child: Text(label(s), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );

    final comparison = ref.watch(comparisonProvider((widget.repoId, from, to)));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        picker(
          t.versionBefore,
          from,
          (v) => setState(() => _from = v),
          const ValueKey('from-version'),
        ),
        const SizedBox(height: 12),
        picker(
          t.versionAfter,
          to,
          (v) => setState(() => _to = v),
          const ValueKey('to-version'),
        ),
        const SizedBox(height: 16),
        switch (comparison) {
          AsyncData(:final value) when value.isEmpty => Text(t.noStudyFiles),
          AsyncData(:final value) => Column(
            children: [for (final c in value) _ChangeTile(change: c)],
          ),
          AsyncError() => Text(t.errorUnexpected),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ],
    );
  }
}

class _ChangeTile extends StatelessWidget {
  const _ChangeTile({required this.change});

  final FileChange change;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final diff = change.diff;
    final status = switch (change.status) {
      ChangeStatus.same => t.changeSame,
      ChangeStatus.modified when diff == null => t.changeModifiedNotStored,
      ChangeStatus.modified => t.changeModified(
        diff!.addedCount,
        diff.removedCount,
      ),
      ChangeStatus.added => t.changeAdded,
      ChangeStatus.removed => t.changeRemoved,
    };
    return ListTile(
      key: ValueKey('change-${change.path}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(switch (change.status) {
        ChangeStatus.same => Icons.check,
        ChangeStatus.modified => Icons.difference_outlined,
        ChangeStatus.added => Icons.add_circle_outline,
        ChangeStatus.removed => Icons.remove_circle_outline,
      }),
      title: Text(change.path),
      subtitle: Text(status),
      onTap: diff == null || !diff.hasChanges
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FileDiffScreen(path: change.path, diff: diff),
              ),
            ),
    );
  }
}

/// Changed parts of one file with a few lines of context.
class FileDiffScreen extends ConsumerWidget {
  const FileDiffScreen({super.key, required this.path, required this.diff});

  final String path;
  final LineDiff diff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = ref.watch(settingsProvider.select((s) => s.codeScale));
    final style = codeStyle(context, scale: scale);
    final hunks = diff.hunks();
    return Scaffold(
      appBar: AppBar(title: Text(path.split('/').last)),
      body: ReadableWidth(
        maxWidth: ReadableWidth.code,
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: hunks.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  [
                    path,
                    t.changeModified(diff.addedCount, diff.removedCount),
                    if (diff.approximate) t.diffApproximate,
                  ].join(' • '),
                  style: theme.textTheme.bodySmall,
                ),
              );
            }
            final hunk = hunks[i - 1];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: FullWidthLines(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final l in hunk.lines)
                      Semantics(
                        label: switch (l.type) {
                          DiffType.added =>
                            '${t.lineAdded} ${l.newLine}: ${l.text}',
                          DiffType.removed =>
                            '${t.lineRemoved} ${l.oldLine}: ${l.text}',
                          DiffType.same => '${l.newLine}: ${l.text}',
                        },
                        excludeSemantics: true,
                        child: Container(
                          color: switch (l.type) {
                            DiffType.added => scheme.primaryContainer,
                            DiffType.removed => scheme.errorContainer,
                            DiffType.same => null,
                          },
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1,
                          ),
                          child: Text(
                            '${_num(l.oldLine)} ${_num(l.newLine)} '
                            '${switch (l.type) {
                              DiffType.added => '+',
                              DiffType.removed => '-',
                              DiffType.same => ' ',
                            }} ${expandTabs(l.text)}',
                            style: style,
                            softWrap: false,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static String _num(int? n) => (n?.toString() ?? '').padLeft(4);
}
