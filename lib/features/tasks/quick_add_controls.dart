// Quick-add tool buttons and active value presentation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'quick_add_sheet.dart';

// Keep existing field and submit margins, but let the strip use the available
// gutters before reducing the gap between its six independent targets.
class _QuickContent extends StatelessWidget {
  const _QuickContent({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final child in children)
        if (child is QhToolStrip)
          child
        else
          Padding(
            key: child.key,
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.lg),
            child: child,
          ),
    ],
  );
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
        borderRadius: BorderRadius.circular(QhRadii.icon),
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
