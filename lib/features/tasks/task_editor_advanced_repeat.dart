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
    _FieldLabel(title: '重复', icon: Symbols.repeat_rounded),
    const SizedBox(height: QhSpacing.xs),
    Wrap(
      spacing: QhSpacing.xs,
      runSpacing: QhSpacing.xs,
      children: [
        for (final repeat in TaskRepeatKind.values)
          ChoiceChip(
            label: Text(repeat.label),
            selected: _repeatKind == repeat,
            onSelected: (_) => _selectRepeatKind(repeat),
          ),
      ],
    ),
    if (_repeatKind == TaskRepeatKind.yearlyLunar && _dueDate != null)
      Padding(
        padding: const EdgeInsets.only(top: QhSpacing.xs),
        child: Builder(
          builder: (context) {
            final lunar = LunarCalendar.fromSolar(_dueDate!);
            if (lunar == null) return const SizedBox.shrink();
            return Text(
              '${LunarCalendar.repeatLabel(lunar.month, lunar.day, isLeapMonth: lunar.isLeapMonth)}；修改任务日期可同步调整',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: QhPalette.of(context).mutedStrong,
              ),
            );
          },
        ),
      ),
    if (_repeatKind != TaskRepeatKind.none) ...[
      const SizedBox(height: QhSpacing.xs),
      Row(
        children: [
          Text(
            _repeatKind == TaskRepeatKind.ebbinghaus ? '之后每' : '间隔',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(width: QhSpacing.xs),
          SizedBox(
            width: 76,
            child: TextFormField(
              initialValue:
                  _repeatKind == TaskRepeatKind.ebbinghaus &&
                      _repeatConfig['interval'] is int
                  ? '${_repeatConfig['interval']}'
                  : '$_repeatInterval',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                suffixText: _repeatKind == TaskRepeatKind.ebbinghaus
                    ? '天'
                    : null,
              ),
              onChanged: (value) {
                final parsed = int.tryParse(value);
                if (parsed == null || parsed < 1 || parsed > 99) {
                  return;
                }
                _updateState(() {
                  _repeatInterval = parsed;
                  if (_repeatKind == TaskRepeatKind.ebbinghaus) {
                    _repeatConfig = {..._repeatConfig, 'interval': parsed};
                  }
                  _dirty = true;
                });
              },
            ),
          ),
        ],
      ),
      if (_repeatKind == TaskRepeatKind.weekly ||
          _repeatKind == TaskRepeatKind.custom) ...[
        const SizedBox(height: QhSpacing.sm),
        Text('星期', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: QhSpacing.xs),
        Wrap(
          spacing: QhSpacing.xs,
          runSpacing: QhSpacing.xs,
          children: [
            for (var day = 0; day < 7; day++)
              FilterChip(
                label: Text(
                  '周${const ['日', '一', '二', '三', '四', '五', '六'][day]}',
                ),
                selected: _repeatWeekDays.contains(day),
                onSelected: (selected) {
                  final next = {..._repeatWeekDays};
                  if (selected) {
                    next.add(day);
                  } else if (next.length > 1) {
                    next.remove(day);
                  }
                  _updateState(() {
                    _repeatWeekDays = next;
                    _repeatConfig = {
                      ..._repeatConfig,
                      'weekDays': next.toList()..sort(),
                    };
                    _dirty = true;
                  });
                },
              ),
          ],
        ),
      ],
      if (_repeatKind == TaskRepeatKind.ebbinghaus)
        Padding(
          padding: const EdgeInsets.only(top: QhSpacing.xs),
          child: Text(
            '从任务日期起按 1、2、4、7、15 天复习；最后一次复习后按上方间隔继续。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
          ),
        ),
      const SizedBox(height: QhSpacing.sm),
      Text('结束条件', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: QhSpacing.xs),
      Wrap(
        spacing: QhSpacing.xs,
        runSpacing: QhSpacing.xs,
        children: [
          for (final entry in const [
            ('never', '永不结束'),
            ('date', '指定日期'),
            ('count', '重复次数'),
          ])
            ChoiceChip(
              label: Text(entry.$2),
              selected: _repeatEndType == entry.$1,
              onSelected: (_) => _updateState(() {
                _repeatEndType = entry.$1;
                if (entry.$1 == 'never') {
                  _repeatUntil = null;
                  _repeatConfig = {..._repeatConfig, 'endType': 'never'}
                    ..remove('endDate')
                    ..remove('endCount');
                } else if (entry.$1 == 'date') {
                  _repeatUntil ??= _dueDate;
                  if (_repeatUntil != null) {
                    _repeatConfig = {
                      ..._repeatConfig,
                      'endType': 'date',
                      'endDate': isoDate(_repeatUntil!),
                    }..remove('endCount');
                  }
                } else {
                  _repeatConfig = {
                    ..._repeatConfig,
                    'endType': 'count',
                    'endCount': _repeatEndCount,
                  }..remove('endDate');
                }
                _dirty = true;
              }),
            ),
        ],
      ),
      if (_repeatEndType == 'date') ...[
        const SizedBox(height: QhSpacing.xs),
        OutlinedButton(
          onPressed: _pickRepeatUntil,
          child: Text(
            _repeatUntil == null
                ? '选择结束日期'
                : '至 ${_repeatUntil!.year}年${_repeatUntil!.month}月${_repeatUntil!.day}日',
          ),
        ),
      ],
      if (_repeatEndType == 'count') ...[
        const SizedBox(height: QhSpacing.xs),
        Row(
          children: [
            Text('共', style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(width: QhSpacing.xs),
            SizedBox(
              width: 88,
              child: TextFormField(
                initialValue: '$_repeatEndCount',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(suffixText: '次'),
                onChanged: (value) {
                  final parsed = int.tryParse(value);
                  if (parsed == null || parsed < 1 || parsed > 9999) {
                    return;
                  }
                  _updateState(() {
                    _repeatEndCount = parsed;
                    _repeatConfig = {..._repeatConfig, 'endCount': parsed};
                    _dirty = true;
                  });
                },
              ),
            ),
          ],
        ),
      ],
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
