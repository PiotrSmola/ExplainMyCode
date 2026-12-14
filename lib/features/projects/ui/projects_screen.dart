import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/layout/list_detail_layout.dart';
import '../../../core/opening.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../demo/sample_project.dart';
import '../../settings/settings_screen.dart';
import '../../study/application/providers.dart';
import '../domain/repo_ref.dart';
import '../application/providers.dart';
import 'messages.dart';
import 'project_screen.dart';
import 'repo_preview_screen.dart';

/// The projects tab. Windows with room for two panes show the selected
/// project beside the list; narrower ones open it on its own screen.
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  void _open(int repoId) {
    if (!mounted) return;
    ref.read(selectedProjectProvider.notifier).state = repoId;
    if (ListDetailLayout.splits(context)) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ProjectScreen(repoId: repoId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final projects = ref.watch(projectsProvider).value ?? const [];
    final chosen = ref.watch(selectedProjectProvider);
    final selected = projects.any((p) => p.repository.repoId == chosen)
        ? chosen
        : null;
    final split = projects.isNotEmpty && ListDetailLayout.splits(context);
    final list = Scaffold(
      appBar: AppBar(
        title: Text(t.appTitle),
        actions: const [SettingsButton()],
      ),
      body: ReadableWidth(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const AddProjectForm(),
            const SizedBox(height: 24),
            ProjectList(split: split, selectedId: selected, onOpen: _open),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const ValueKey('try-example'),
              icon: const Icon(Icons.school_outlined),
              label: Text(t.tryExample),
              onPressed: ref.watch(openingProvider)
                  ? null
                  : () => openSampleProject(context, ref, open: _open),
            ),
          ],
        ),
      ),
    );
    return ListDetailLayout(
      list: list,
      detail: !split
          ? null
          : selected == null
          ? DetailPlaceholder(
              icon: Icons.folder_open_outlined,
              message: t.selectProjectHint,
            )
          : ProjectScreen(key: ValueKey(selected), repoId: selected),
    );
  }
}

/// Text field for a GitHub link with an explicit paste action.
class AddProjectForm extends StatefulWidget {
  const AddProjectForm({super.key});

  @override
  State<AddProjectForm> createState() => _AddProjectFormState();
}

class _AddProjectFormState extends State<AddProjectForm> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    // The clipboard is read only after an explicit tap and never logged.
    String text;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text?.trim() ?? '';
    } on Object {
      text = '';
    }
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() => _error = Strings.of(context)!.clipboardEmpty);
      return;
    }
    _controller.text = text;
    _submit();
  }

  void _submit() {
    final t = Strings.of(context)!;
    final result = parseRepoLink(_controller.text);
    switch (result) {
      case RepoLinkRejected(:final problem):
        setState(() => _error = linkProblemText(t, problem));
      case RepoLinkAccepted(:final ref, :final pointedInside):
        setState(() => _error = null);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RepoPreviewScreen(
              repo: ref,
              pointedInside: pointedInside,
              linkedBlob: result.linkedBlob,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Nodes of their own, so that a screen reader announces the title
        // as a heading and does not read both with the text field.
        Semantics(
          container: true,
          header: true,
          child: Text(t.addProjectTitle, style: theme.textTheme.titleLarge),
        ),
        const SizedBox(height: 4),
        Semantics(
          container: true,
          child: Text(t.addProjectHint, style: theme.textTheme.bodyMedium),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('repo-link'),
          controller: _controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: t.repoLinkLabel,
            hintText: 'https://github.com/owner/name',
            errorText: _error,
            errorMaxLines: 4,
            prefixIcon: const Icon(Icons.link),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('paste'),
              icon: const Icon(Icons.content_paste),
              label: Text(t.paste),
              onPressed: _paste,
            ),
            FilledButton.icon(
              key: const ValueKey('load'),
              icon: const Icon(Icons.download_outlined),
              label: Text(t.load),
              onPressed: _submit,
            ),
          ],
        ),
      ],
    );
  }
}

/// Saved projects, available without a network connection.
class ProjectList extends ConsumerWidget {
  const ProjectList({
    super.key,
    required this.onOpen,
    this.split = false,
    this.selectedId,
  });

  final ValueChanged<int> onOpen;

  /// Whether projects open beside the list. Tiles then mark the open project
  /// instead of pointing to another screen.
  final bool split;

  /// The project open beside the list, if any.
  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final projects = ref.watch(projectsProvider).value ?? const [];
    if (projects.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.yourProjects, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        for (final p in projects)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            color: split && p.repository.repoId == selectedId
                ? theme.colorScheme.secondaryContainer
                : null,
            child: ListTile(
              key: ValueKey('project-${p.repository.repoId}'),
              selected: split && p.repository.repoId == selectedId,
              selectedColor: theme.colorScheme.onSecondaryContainer,
              leading: Icon(
                p.repository.builtIn
                    ? Icons.school_outlined
                    : Icons.folder_outlined,
              ),
              title: Text('${p.repository.owner}/${p.repository.name}'),
              subtitle: Text(
                [
                  t.fileCount(p.fileCount),
                  t.cardCount(p.cardCount),
                  if (p.dueCount > 0) t.dueCount(p.dueCount),
                ].join(' • '),
              ),
              trailing: split ? null : const Icon(Icons.chevron_right),
              onTap: () => onOpen(p.repository.repoId),
            ),
          ),
      ],
    );
  }
}

/// Installs the built-in example if needed and opens it with [open], or by
/// default on its own screen.
Future<void> openSampleProject(
  BuildContext context,
  WidgetRef ref, {
  ValueChanged<int>? open,
}) {
  final navigator = Navigator.of(context);
  final library = ref.read(libraryProvider);
  final cards = ref.read(cardRepositoryProvider);
  return ref.read(openingProvider.notifier).run(() async {
    final id = await installSampleProject(library, cards);
    if (open != null) {
      open(id);
      return;
    }
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => ProjectScreen(repoId: id)),
      ),
    );
  });
}
