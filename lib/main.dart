import 'domain/recall.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

import 'l10n/strings.dart';

void main() => runApp(const Starter());

class Starter extends StatelessWidget {
  const Starter({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ExplainMyCode',
    debugShowCheckedModeBanner: false,
    localizationsDelegates: const [
      Strings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: Strings.supportedLocales,
    theme: ThemeData(colorSchemeSeed: const Color(0xff4b49bf)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xffa5a6ff),
      brightness: Brightness.dark,
    ),
    home: const Demo(),
  );
}

class Demo extends StatefulWidget {
  const Demo({super.key});
  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  bool visible = false;

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('ExplainMyCode')),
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
