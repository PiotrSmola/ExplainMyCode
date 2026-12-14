import 'package:material_ui/material_ui.dart';

/// Material 3 window size classes, decided by the width of the window:
/// phones in portrait are compact, unfolded foldables and tablets in portrait
/// are medium, tablets and phones in landscape are expanded.
enum WindowClass {
  compact,
  medium,
  expanded;

  static const double mediumMinWidth = 600;
  static const double expandedMinWidth = 840;

  static WindowClass forWidth(double width) => width >= expandedMinWidth
      ? expanded
      : width >= mediumMinWidth
      ? medium
      : compact;

  /// Class of the window around [context]. Rebuilds only when its size
  /// changes.
  static WindowClass of(BuildContext context) =>
      forWidth(MediaQuery.sizeOf(context).width);
}
