import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import 'recall.dart';

/// Built-in card that works without a network connection.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  bool visible = false;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(t.tryExample)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  t.tag.toUpperCase(),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(t.heading, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 12),
                Text(t.question),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: SelectableText(
                      visible ? example : maskLine(example, 3),
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  key: const ValueKey('toggle'),
                  onPressed: () => setState(() => visible = !visible),
                  child: Text(visible ? t.hide : t.show),
                ),
                if (visible) ...[
                  const SizedBox(height: 20),
                  Text(t.answer, style: theme.textTheme.titleLarge),
                  Text(t.extra),
                ],
                const SizedBox(height: 24),
                Text(t.note, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
