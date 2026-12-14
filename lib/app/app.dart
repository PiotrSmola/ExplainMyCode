import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/layout/snack_bars.dart';
import '../features/settings/settings.dart';
import '../l10n/strings.dart';
import 'home_shell.dart';
import 'theme.dart';

class ExplainMyCodeApp extends ConsumerWidget {
  const ExplainMyCodeApp({super.key, this.scaffoldMessengerKey});

  /// For messages that belong to no screen, such as one shown at start.
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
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
      builder: (context, child) => ReadableSnackBars(child: child!),
      home: const HomeShell(),
    );
  }
}
