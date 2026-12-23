// Advanced repeat options, exceptions and one-off instance actions.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorAdvancedRepeat on _TaskEditorSheetState {
  List<Widget> _advancedRepeatFields(
    BuildContext context,
    QhPalette palette,
    List<(String, Map<String, dynamic>)> instanceEntries,
  ) => [
    const SizedBox(height: QhSpacing.lg),
    ListTile(
      leading: const Icon(Symbols.repeat_rounded),
      title: const Text('重复'),
      trailing: Text(_rule.summary),
      onTap: () async {
        final base = _dueDate ?? dateOnly(DateTime.now());
        final result = await showScheduleRepeatSheet(context, _rule, base);
        if (!mounted || result == null || identical(result, _rule)) return;
        _updateState(() {
          _rule = result;
          if (result.kind != TaskRepeatKind.none) {
            _dueDate ??= base;
          } else {
            _excludeDates = const [];
          }
          _dirty = true;
        });
      },
    ),
    if (_repeatKind != TaskRepeatKind.none) ...[
      const SizedBox(height: QhSpacing.sm),
      Wrap(
        spacing: QhSpacing.xs,
        runSpacing: QhSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final date in _excludeDates)
            InputChip(
              label: Text('排除 $date'),
              onDeleted: () => _updateState(() {
                _excludeDates = _excludeDates
                    .where((item) => item != date)
                    .toList();
                _dirty = true;
              }),
            ),
          ActionChip(
            avatar: const Icon(Symbols.event_busy_rounded, size: 16),
            label: const Text('排除日期'),
            onPressed: _pickExcludeDate,
          ),
        ],
      ),
      if (instanceEntries.isNotEmpty) ...[
        const SizedBox(height: QhSpacing.sm),
        Text('单次调整', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: QhSpacing.xs),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(QhRadii.md),
            border: Border.all(color: palette.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < instanceEntries.length; index++) ...[
                if (index > 0) Divider(height: 1, color: palette.line),
                Builder(
                  builder: (context) {
                    final date = instanceEntries[index].$1;
                    final skipped = _occurrenceSkipped(
                      instanceEntries[index].$2,
                    );
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.sm,
                      ),
                      leading: Icon(
                        skipped
                            ? Symbols.block_rounded
                            : Symbols.edit_calendar_rounded,
                        size: 20,
                        color: skipped ? palette.highRed : palette.primary,
                      ),
                      title: Text(skipped ? '已跳过 $date' : '已调整 $date'),
                      trailing: TextButton(
                        onPressed: () =>
                            _updateInstanceOverride(date, skipped: skipped),
                        child: Text(skipped ? '恢复本次' : '清除调整'),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    ],
  ];
}
