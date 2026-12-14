import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'pane_split.dart';
import 'window_class.dart';

/// Lets snack bars float at a readable width once the window is wider than
/// a phone. On compact windows they keep their usual full-width look.
///
/// Place it above a [Scaffold]. The width comes from the space this widget
/// gets, so the snack bar of a pane stays inside that pane. Across the whole
/// window, snack bars keep to the left of a fold that splits it.
///
/// Only the margins follow the window, never the snack bar width: themes
/// are animated, and a width cannot be animated between a fixed and a
/// floating snack bar.
class ReadableSnackBars extends StatelessWidget {
  const ReadableSnackBars({super.key, required this.child});

  /// The widest a floating snack bar gets.
  static const double maxWidth = 560;

  static const double _margin = 16;

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = SnackBarTheme.of(context);
      return SnackBarTheme(
        data: WindowClass.of(context) == WindowClass.compact
            ? theme
            : theme.copyWith(
                behavior: SnackBarBehavior.floating,
                insetPadding: _insets(context, constraints),
              ),
        child: child,
      );
    },
  );

  static EdgeInsets _insets(BuildContext context, BoxConstraints constraints) {
    final window = MediaQuery.sizeOf(context);
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : window.width;
    // Space on the right that snack bars leave free.
    var right = 0.0;
    final hinge = PaneSplit.hinge(
      window,
      MediaQuery.displayFeaturesOf(context),
    );
    if (hinge != null && width >= window.width) right = width - hinge.left;
    final side = math.max(_margin, (width - right - maxWidth) / 2);
    return EdgeInsets.fromLTRB(side, 5, side + right, 10);
  }
}
