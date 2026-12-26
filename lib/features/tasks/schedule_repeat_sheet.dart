// Shared bottom form for quick add and task editing.
// Cancel, system back and backdrop dismissal discard the local copy.
// Only the parent schedule may apply a returned rule to its draft.
import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_theme.dart';
import '../../design/qh_components.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';
import '../../domain/services/schedule_repeat.dart';

Future<ScheduleRepeat?> showScheduleRepeatSheet(
  BuildContext context,
  ScheduleRepeat initial,
  DateTime base,
) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<ScheduleRepeat>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (_) =>
        QhAppearancePage(page: 'repeat', child: _RepeatSheet(initial, base)),
  );
}

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet(this.initial, this.base);
  final ScheduleRepeat initial;
  final DateTime base;
  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  late ScheduleRepeat rule;
  late String every, count, end;
  late DateTime? until;
  late Set<int> days;
  late int monthDay;
  bool changed = false;
  DateTime get base => widget.base;
  @override
  void initState() {
    super.initState();
    _read(widget.initial);
  }

  void _read(ScheduleRepeat value) {
    rule = value;
    every = value.interval.toString();
    count = (value.config['endCount'] ?? 1).toString();
    until = value.effectiveUntil;
    end = value.config['endType'] is String
        ? value.config['endType'] as String
        : (until == null ? 'never' : 'date');
    days = value.weekdays;
    if (days.isEmpty) days.add(base.weekday % 7);
    monthDay = value.monthDays.firstOrNull ?? base.day;
  }

  void _edit(VoidCallback update) => setState(() {
    changed = true;
    update();
  });

  Future<void> _chooseEnd() async {
    final first = base;
    final selected = until == null || until!.isBefore(first) ? first : until!;
    final date = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: first,
      lastDate: DateTime(selected.year > 2100 ? selected.year : 2100, 12, 31),
      helpText: '重复结束日期',
    );
    if (date != null && mounted) _edit(() => until = date);
  }

  // Exception edits stay in this sheet until both the rule and task are saved.
  void _replaceExceptions(Map<String, dynamic> config) {
    setState(
      () => rule = ScheduleRepeat(
        kind: rule.kind,
        interval: rule.interval,
        until: rule.until,
        config: config,
      ),
    );
  }

  void _exclude(List<String> dates) {
    final config = Map<String, dynamic>.of(rule.config)..remove('excludeDates');
    if (dates.isNotEmpty) config['excludeDates'] = dates..sort();
    _replaceExceptions(config);
  }

  Future<void> _addException() async {
    final day = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: base,
      lastDate: DateTime(base.year > 2100 ? base.year : 2100, 12, 31),
      helpText: '排除日期',
    );
    if (!mounted || day == null) return;
    _exclude({...rule.exclusions, isoDate(day)}.toList());
  }

  List<Widget> _exceptions() {
    final raw = rule.config['instances'];
    final entries = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final dates = entries.keys.where((k) => entries[k] is Map).toList()..sort();
    return [
      _group('重复例外', [
        for (final date in rule.exclusions)
          InputChip(
            label: Text('排除 $date'),
            onDeleted: () => _exclude(rule.exclusions..remove(date)),
          ),
        ActionChip(label: const Text('排除日期'), onPressed: _addException),
      ]),
      for (final date in dates)
        Builder(
          builder: (context) {
            final value = Map<String, dynamic>.from(entries[date] as Map);
            final skipped =
                value['deleted'] == true ||
                (value.containsKey('date') && value['date'] == null);
            if (!skipped && value.keys.every((k) => k == 'completed')) {
              return const SizedBox.shrink();
            }
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(skipped ? '已跳过 $date' : '已调整 $date'),
              trailing: TextButton(
                onPressed: () {
                  if (skipped) {
                    value.remove('deleted');
                    if (value['date'] == null) value.remove('date');
                  } else {
                    value.removeWhere((key, _) => key != 'completed');
                  }
                  if (value.isEmpty) {
                    entries.remove(date);
                  } else {
                    entries[date] = value;
                  }
                  final config = Map<String, dynamic>.of(rule.config)
                    ..remove('instances');
                  if (entries.isNotEmpty) config['instances'] = entries;
                  _replaceExceptions(config);
                },
                child: Text(skipped ? '恢复本次' : '清除调整'),
              ),
            );
          },
        ),
    ];
  }

  bool _valid(String value, int limit) {
    final number = int.tryParse(value);
    return number != null && number >= 1 && number <= limit;
  }

  Widget _number(
    String label,
    String value,
    int limit,
    String suffix,
    ValueChanged<String> write,
  ) {
    return TextFormField(
      key: ValueKey((rule.kind, label)),
      initialValue: value,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        errorText: _valid(value, limit) ? null : '请输入 1–$limit',
      ),
      onChanged: (v) => _edit(() => write(v)),
    );
  }

  Widget _group(String label, List<Widget> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: QhSpacing.xs),
      Wrap(spacing: QhSpacing.xs, runSpacing: QhSpacing.xxs, children: items),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final kind = rule.kind;
    final active = kind != TaskRepeatKind.none;
    final dateError = end == 'date' && (until == null || until!.isBefore(base));
    final valid =
        !active ||
        rule.complex ||
        (_valid(every, 99) &&
            !dateError &&
            (end != 'count' || _valid(count, 9999)));
    final lunar = kind == TaskRepeatKind.yearlyLunar
        ? LunarCalendar.fromSolar(base)
        : null;
    final palette = QhPalette.of(context);
    final unit = switch (kind) {
      TaskRepeatKind.daily => '天',
      TaskRepeatKind.weekly => '周',
      TaskRepeatKind.monthly => '月',
      _ => '年',
    };
    final fields = <Widget>[
      _group('频率', [
        for (final option in ScheduleRepeat.choices)
          ChoiceChip(
            label: Text(
              option == TaskRepeatKind.yearlyLunar ? '每年农历' : option.label,
            ),
            selected: !rule.complex && kind == option,
            onSelected: (selected) {
              if (selected) _edit(() => _read(rule.changeKind(option, base)));
            },
          ),
      ]),
      if (rule.complex)
        Text('当前规则：${rule.summary}。选择上方频率可改为常用规则。')
      else if (active) ...[
        _number('重复间隔', every, 99, unit, (v) => every = v),
        if (kind == TaskRepeatKind.weekly)
          _group('星期', [
            for (final day in const [1, 2, 3, 4, 5, 6, 0])
              FilterChip(
                label: Text('周${'日一二三四五六'[day]}'),
                selected: days.contains(day),
                onSelected: (v) => _edit(() {
                  if (v) {
                    days.add(day);
                  } else if (days.length > 1) {
                    days.remove(day);
                  }
                }),
              ),
          ]),
        if (kind == TaskRepeatKind.monthly) ...[
          _group('每月日期', [
            QhMenuButton<int>(
              tooltip: '选择每月日期',
              itemBuilder: (_) => [
                for (var day = 1; day <= 31; day++)
                  PopupMenuItem(
                    value: day,
                    child: Row(
                      children: [
                        Expanded(child: Text('$day 日')),
                        if (day == monthDay) const Icon(Icons.check),
                      ],
                    ),
                  ),
              ],
              onSelected: (day) => _edit(() => monthDay = day),
              child: Chip(
                label: Text('每月 $monthDay 日'),
                avatar: const Icon(Icons.expand_more),
              ),
            ),
            ChoiceChip(
              label: const Text('月末'),
              selected: monthDay == 31,
              onSelected: (_) => _edit(() => monthDay = 31),
            ),
          ]),
          const Text('短月份自动落在当月最后一天。'),
        ],
        if (kind == TaskRepeatKind.yearly)
          Text('每年 ${base.month} 月 ${base.day} 日，随任务日期调整。'),
        if (kind == TaskRepeatKind.yearlyLunar)
          Text(
            lunar == null
                ? '当前日期超出农历范围，请调整任务日期。'
                : '每年${LunarCalendar.repeatLabel(lunar.month, lunar.day, isLeapMonth: lunar.isLeapMonth)}，随任务日期调整。',
          ),
        _group('结束条件', [
          for (final entry in const [
            ('never', '永不结束'),
            ('date', '指定日期'),
            ('count', '重复次数'),
          ])
            ChoiceChip(
              label: Text(entry.$2),
              selected: end == entry.$1,
              onSelected: (_) => _edit(() {
                end = entry.$1;
                if (end == 'date') until ??= base;
              }),
            ),
        ]),
        if (end == 'date')
          OutlinedButton(
            onPressed: _chooseEnd,
            child: Text(until == null ? '选择结束日期' : '至 ${isoDate(until!)}'),
          ),
        if (dateError)
          Text('结束日期不能早于任务日期', style: TextStyle(color: palette.highRed)),
        if (end == 'count')
          _number('重复次数', count, 9999, '次后结束', (v) => count = v),
      ],
      if (active) ..._exceptions(),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('重复', style: Theme.of(context).textTheme.titleLarge),
              trailing: IconButton(
                tooltip: '关闭重复设置',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('按日期动态生成，不会提前创建未来任务。'),
                    for (final item in fields) ...[
                      const SizedBox(height: QhSpacing.md),
                      item,
                    ],
                  ],
                ),
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
                vertical: QhSpacing.xs,
              ),
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: active
                        ? () => Navigator.pop(context, const ScheduleRepeat())
                        : null,
                    child: const Text('清除重复'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed:
                        valid &&
                            !(changed &&
                                kind == TaskRepeatKind.yearlyLunar &&
                                lunar == null)
                        ? () {
                            Navigator.pop(
                              context,
                              !changed || !active || rule.complex
                                  ? rule
                                  : rule.resolve(
                                      base,
                                      int.parse(every),
                                      end,
                                      until,
                                      int.tryParse(count) ?? 1,
                                      days,
                                      monthDay,
                                    ),
                            );
                          }
                        : null,
                    child: const Text('完成'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
