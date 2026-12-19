// Board assignment controls for the task editor's advanced properties.
part of 'task_editor_sheet.dart';

class _EditorBoardColumn extends StatelessWidget {
  const _EditorBoardColumn({
    required this.columns,
    required this.value,
    required this.onChanged,
  });

  final List<BoardColumn> columns;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: QhSpacing.lg),
      _FieldLabel(title: '看板列', icon: Symbols.view_kanban_rounded),
      const SizedBox(height: QhSpacing.xs),
      Wrap(
        spacing: QhSpacing.xs,
        runSpacing: QhSpacing.xs,
        children: [
          ChoiceChip(
            label: const Text('默认'),
            selected: value.isEmpty,
            onSelected: (_) => onChanged(''),
          ),
          // Terminal columns belong to the completion flow, not this picker.
          for (final column in columns)
            if (column.id != 'completed' && column.id != 'abandoned')
              ChoiceChip(
                label: Text(column.name),
                selected: value == column.id,
                onSelected: (_) => onChanged(column.id),
              ),
        ],
      ),
    ],
  );
}
