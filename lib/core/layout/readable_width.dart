import 'package:material_ui/material_ui.dart';

/// Centres [child] and caps its width, so that lines of text, forms, buttons
/// and list tiles do not stretch across a tablet or a phone in landscape.
/// Content also stays clear of display cutouts and system bars.
///
/// On a phone in portrait the window is narrower than every limit, so the
/// content looks as if it was not wrapped at all.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({
    super.key,
    this.maxWidth = text,
    this.safeArea = true,
    required this.child,
  });

  /// Text, forms, settings and study cards.
  static const double text = 720;

  /// Lists of files, folders and cards.
  static const double list = 840;

  /// Source code, whose lines are long.
  static const double code = 1000;

  final double maxWidth;

  /// Whether to keep clear of cutouts and system bars. Bars that already do
  /// it themselves turn it off.
  final bool safeArea;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Widget content = Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    return safeArea ? SafeArea(child: content) : content;
  }
}
