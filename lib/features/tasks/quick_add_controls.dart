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

/// Short commands keep the anchor. Larger collections retain the same
/// selection and secondary action in a searchable bottom sheet.
class _QuickChoices extends StatelessWidget {
  const _QuickChoices({
    required this.label,
    required this.choices,
    required this.isSelected,
    required this.tooltip,
    required this.itemBuilder,
    required this.onSelected,
    required this.child,
    this.more,
  });
  final String label;
  final String tooltip;
  final Map<String, String> choices;
  final bool Function(String) isSelected;
  final (String, String)? more;
  final List<PopupMenuEntry<String>> Function(BuildContext) itemBuilder;
  final ValueChanged<String> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (choices.length <= 8) {
      return QhMenuButton<String>(
        tooltip: tooltip,
        itemBuilder: itemBuilder,
        onSelected: onSelected,
        child: child,
      );
    }
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () async {
          final result = await showChoiceSheet<String>(
            context,
            title: label,
            selected: '',
            choices: choices,
            isSelected: isSelected,
            extraAction: more == null
                ? null
                : Builder(
                    builder: (sheet) => ListTile(
                      title: Text(more!.$2),
                      onTap: () => Navigator.pop(sheet, more!.$1),
                    ),
                  ),
          );
          if (context.mounted && result != null) onSelected(result);
        },
        child: child,
      ),
    );
  }
}
