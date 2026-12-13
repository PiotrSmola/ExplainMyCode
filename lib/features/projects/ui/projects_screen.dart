import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../l10n/strings.dart';
import '../../demo/demo_screen.dart';
import '../domain/repo_ref.dart';
import 'messages.dart';
import 'repo_preview_screen.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(t.appTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const AddProjectForm(),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const ValueKey('try-example'),
                  icon: const Icon(Icons.school_outlined),
                  label: Text(t.tryExample),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const DemoScreen()),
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
