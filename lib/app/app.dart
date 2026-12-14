import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/layout/window_class.dart';
import '../features/settings/settings.dart';
import '../l10n/strings.dart';
import 'home_shell.dart';
import 'theme.dart';

class ExplainMyCodeApp extends ConsumerWidget {
  const ExplainMyCodeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      onGenerateTitle: (context) => Strings.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        Strings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: Strings.supportedLocales,
      locale: settings.localeCode == null ? null : Locale(settings.localeCode!),
      themeMode: settings.themeMode,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      builder: (context, child) => Theme(
        data: adaptToWindow(Theme.of(context), WindowClass.of(context)),
        child: child!,
      ),
      home: const HomeShell(),
    );
  }
}
