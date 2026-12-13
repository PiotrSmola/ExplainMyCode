import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../l10n/strings.dart';
import '../../demo/sample_project.dart';
import '../../settings/settings_screen.dart';
import '../../study/application/providers.dart';
import '../domain/repo_ref.dart';
import '../application/providers.dart';
import 'messages.dart';
import 'project_screen.dart';
import 'repo_preview_screen.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.appTitle),
        actions: const [SettingsButton()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const AddProjectForm(),
                const SizedBox(height: 24),
                const ProjectList(),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const ValueKey('try-example'),
                  icon: const Icon(Icons.school_outlined),
                  label: Text(t.tryExample),
                  onPressed: () => openSampleProject(context, ref),
                ),
              ],
            ),
          ),
        ),
      ),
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
            builder: (_) =>
                RepoPreviewScreen(repo: ref, pointedInside: pointedInside),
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
        Text(t.addProjectTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(t.addProjectHint, style: theme.textTheme.bodyMedium),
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
  const ProjectList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final projects = ref.watch(projectsProvider).value ?? const [];
    if (projects.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.yourProjects, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        for (final p in projects)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              key: ValueKey('project-${p.repository.repoId}'),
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
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProjectScreen(repoId: p.repository.repoId),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Installs the built-in example if needed and opens it.
Future<void> openSampleProject(BuildContext context, WidgetRef ref) async {
  final navigator = Navigator.of(context);
  final id = await installSampleProject(
    ref.read(libraryProvider),
    ref.read(cardRepositoryProvider),
  );
  await navigator.push(
    MaterialPageRoute<void>(builder: (_) => ProjectScreen(repoId: id)),
  );
}
