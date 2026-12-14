import 'package:material_ui/material_ui.dart';

/// A fact shown as an icon and a text. It has no outline or fill, so it does
/// not look like a chip or button that can be tapped.
class InfoLabel extends StatelessWidget {
  const InfoLabel({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}
