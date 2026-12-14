import 'dart:ui';

import 'window_class.dart';

/// Where a list-detail layout puts the boundary between its panes.
///
/// Both panes are shown when the window is expanded and at least
/// [minSplitHeight] tall, or when a vertical fold or hinge separates it into
/// two parts of at least [minPane] each. A phone in landscape is wide but
/// too short for two panes: it shows one, beside the navigation rail. At such a
/// hinge the list ends where the hinge starts and the detail begins where it
/// ends, so no pane lies across the fold. Otherwise the list takes
/// [listFraction] of the layout, within [minList] and [maxList].
///
/// A fold separates the window while the device is half open, like a book.
/// A foldable opened flat is one continuous screen and gets the layout of
/// any window of its width. A hinge with a width always separates.
///
/// Display features are given in window coordinates, so the layout passes the
/// distance of its own left edge from the left edge of the window, for
/// example the width of a navigation rail.
class PaneSplit {
  const PaneSplit({
    required this.listWidth,
    this.gap = 0,
    this.atHinge = false,
  });

  /// Width of the list pane, measured from the left edge of the layout.
  final double listWidth;

  /// Width of the hinge between the panes; 0 for a fold or a plain divider.
  final double gap;

  /// Whether the panes meet at a fold or hinge.
  final bool atHinge;

  static const double minPane = 280;
  static const double minSplitHeight = 480;
  static const double minList = 320;
  static const double maxList = 440;
  static const double listFraction = 0.4;

  /// The vertical fold or hinge that separates the window and leaves at
  /// least [minPane] of it on both sides. Cutouts, horizontal features and
  /// folds of a device opened flat are ignored.
  static Rect? hinge(Size window, List<DisplayFeature> features) {
    for (final feature in features) {
      if (feature.type == DisplayFeatureType.cutout) continue;
      final bounds = feature.bounds;
      if (bounds.height < bounds.width) continue;
      final separates =
          bounds.width > 0 ||
          feature.type == DisplayFeatureType.hinge ||
          feature.state == DisplayFeatureState.postureHalfOpened;
      if (!separates) continue;
      if (bounds.left >= minPane && window.width - bounds.right >= minPane) {
        return bounds;
      }
    }
    return null;
  }

  /// Whether a list-detail layout in this window shows both panes.
  static bool splits(Size window, List<DisplayFeature> features) =>
      (WindowClass.forWidth(window.width) == WindowClass.expanded &&
          window.height >= minSplitHeight) ||
      hinge(window, features) != null;

  /// Split of a layout that is [width] wide and starts [left] from the left
  /// edge of the window.
  static PaneSplit compute({
    required double width,
    required double left,
    required Size window,
    required List<DisplayFeature> features,
  }) {
    final bounds = hinge(window, features);
    if (bounds != null && bounds.left > left && bounds.right < left + width) {
      return PaneSplit(
        listWidth: bounds.left - left,
        gap: bounds.width,
        atHinge: true,
      );
    }
    return PaneSplit(
      listWidth: (width * listFraction).clamp(minList, maxList).toDouble(),
    );
  }
}
