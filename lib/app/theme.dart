import 'package:material_ui/material_ui.dart';

import '../core/layout/window_class.dart';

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

/// Snack bars float at a limited width once the window is wider than a
/// phone, instead of spanning a tablet.
ThemeData adaptToWindow(ThemeData theme, WindowClass windowClass) =>
    windowClass == WindowClass.compact
    ? theme
    : theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          behavior: SnackBarBehavior.floating,
          width: 560,
        ),
      );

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
