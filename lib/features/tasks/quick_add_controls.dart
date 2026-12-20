// Quick-add tool buttons and active value presentation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'quick_add_sheet.dart';

class _QuickToolButton extends StatelessWidget {
  const _QuickToolButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.value = '',
    this.active = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = active ? palette.primary : palette.mutedStrong;
    return Tooltip(
      message: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.input),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: color,
                  semanticLabel: semanticLabel,
                ),
                if (value.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? palette.primary : palette.mutedStrong,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickToolIcon extends StatelessWidget {
  const _QuickToolIcon({required this.icon, this.active = false, this.color});

  final IconData icon;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final resolved = color ?? (active ? palette.primary : palette.mutedStrong);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
        child: Icon(icon, size: 22, color: resolved),
      ),
    );
  }
}
