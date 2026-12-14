import 'dart:ui' show DisplayFeature;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'pane_split.dart';
import 'snack_bars.dart';

/// A list with the selected item's details beside it, as decided by
/// [PaneSplit]. Without [detail] only the list is shown; the list keeps its
/// state when the window grows or shrinks between the two layouts.
///
/// Folds are given in window coordinates, so the layout has to reach the
/// right edge of the window, as it does beside a navigation rail.
///
/// Each pane is usually a [Scaffold] with its own app bar. The detail pane
/// has its own [ScaffoldMessenger], so its snack bars appear in that pane,
/// above its bottom bar and floating button, and not in the list as well.
/// Give each detail a key of its own, such as the selected item, so that its
/// messages close with it. Snack bars fit the pane that shows them, see
/// [ReadableSnackBars].
class ListDetailLayout extends StatefulWidget {
  const ListDetailLayout({super.key, required this.list, this.detail});

  final Widget list;
  final Widget? detail;

  /// Whether this window has room for both panes. Screens decide with it
  /// whether to open an item beside the list or on its own screen.
  static bool splits(BuildContext context) => PaneSplit.splits(
    MediaQuery.sizeOf(context),
    MediaQuery.displayFeaturesOf(context),
  );

  @override
  State<ListDetailLayout> createState() => _ListDetailLayoutState();
}

class _ListDetailLayoutState extends State<ListDetailLayout> {
  final _listKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final list = KeyedSubtree(key: _listKey, child: widget.list);
    final detail = widget.detail;
    if (detail == null) return list;
    final window = MediaQuery.sizeOf(context);
    final features = MediaQuery.displayFeaturesOf(context);
    final hinge = PaneSplit.hinge(window, features);
    return CustomMultiChildLayout(
      delegate: _PaneLayout(window: window, features: features),
      children: [
        LayoutId(
          id: _Pane.list,
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: ReadableSnackBars(child: list),
          ),
        ),
        LayoutId(
          id: _Pane.divider,
          child: hinge != null && hinge.width > 0
              ? const SizedBox.shrink()
              : const VerticalDivider(width: 1),
        ),
        LayoutId(
          id: _Pane.detail,
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            child: ReadableSnackBars(
              // A new selection starts without the messages of the previous
              // one.
              child: ScaffoldMessenger(
                key: detail.key == null ? null : ValueKey(detail.key),
                child: detail,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _Pane { list, divider, detail }

class _PaneLayout extends MultiChildLayoutDelegate {
  _PaneLayout({required this.window, required this.features});

  final Size window;
  final List<DisplayFeature> features;

  @override
  void performLayout(Size size) {
    final split = PaneSplit.compute(
      width: size.width,
      left: window.width - size.width,
      window: window,
      features: features,
    );
    final listWidth = split.listWidth.clamp(0.0, size.width);
    // A hinge with a width separates the panes on its own; a fold or a
    // plain split gets a thin divider.
    final dividerWidth = split.atHinge && split.gap > 0 ? split.gap : 1.0;
    final detailLeft = (listWidth + dividerWidth).clamp(0.0, size.width);
    layoutChild(
      _Pane.list,
      BoxConstraints.tightFor(width: listWidth, height: size.height),
    );
    positionChild(_Pane.list, Offset.zero);
    layoutChild(
      _Pane.divider,
      BoxConstraints.tightFor(
        width: detailLeft - listWidth,
        height: size.height,
      ),
    );
    positionChild(_Pane.divider, Offset(listWidth, 0));
    layoutChild(
      _Pane.detail,
      BoxConstraints.tightFor(
        width: size.width - detailLeft,
        height: size.height,
      ),
    );
    positionChild(_Pane.detail, Offset(detailLeft, 0));
  }

  @override
  bool shouldRelayout(_PaneLayout oldDelegate) =>
      oldDelegate.window != window ||
      !listEquals(oldDelegate.features, features);
}

/// Shown in the detail pane until an item is chosen. It brings its own
/// background, as panes usually do with their [Scaffold].
class DetailPlaceholder extends StatelessWidget {
  const DetailPlaceholder({
    super.key,
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Material(
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48, color: color),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
