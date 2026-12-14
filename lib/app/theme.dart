import 'package:material_ui/material_ui.dart';

const _lightSeed = Color(0xff4b49bf);
const _darkSeed = Color(0xffa5a6ff);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: dark ? _darkSeed : _lightSeed,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero),
    // Material 3 width limit, so that dialogs on tablets stay readable.
    dialogTheme: const DialogThemeData(
      constraints: BoxConstraints(minWidth: 280, maxWidth: 560),
    ),
  );
}

/// Monospace style used for every code excerpt.
TextStyle codeStyle(BuildContext context, {double scale = 1}) {
  final base = Theme.of(context).textTheme.bodyMedium!;
  return base.copyWith(
    fontFamily: 'monospace',
    fontFamilyFallback: const ['Roboto Mono', 'Droid Sans Mono', 'Courier'],
    fontSize: (base.fontSize ?? 14) * scale,
    height: 1.45,
  );
}
