// Preview and explicit conversion choices. The app never treats the first row
// of an unfamiliar export as a task or changes existing rows during parsing.
// Only the final button returns a command to the caller.
part of 'transfer_page.dart';

class _Choices {
  bool mute = false,
      keepDuplicates = false,
      convert = false,
      mapColumns = false;
  String? projectId;
}

class _CsvPreviewPage extends StatefulWidget {
  const _CsvPreviewPage(this.plan, this.projects, this.destination);
  final ImportPlan plan;
  final List<TaskProject> projects;
  final String destination;
  @override
  State<_CsvPreviewPage> createState() => _CsvPreviewState();
}

class _CsvPreviewState extends State<_CsvPreviewPage> {
  final choice = _Choices();
  bool issues = false;
  @override
  Widget build(BuildContext context) {
    final plan = widget.plan, data = plan.data;
    final count = plan
        .selected(
          convert: choice.convert,
          keepDuplicates: choice.keepDuplicates,
        )
        .length;
    final warnings = data.rows
        .where(
          (r) => r.warnings.isNotEmpty && !plan.duplicates.contains(r.task.id),
        )
        .length;
    final alarms = plan.alarmCount(
      convert: choice.convert,
      keepDuplicates: choice.keepDuplicates,
      mute: choice.mute,
    );
    final selected = plan.selected(
      convert: choice.convert,
      keepDuplicates: choice.keepDuplicates,
    );
    final available = {
      ...plan.matched.keys,
      for (final row in selected) row.task.id,
    };
    final blocked = selected
        .where(
          (row) =>
              row.task.parentId != null &&
              !available.contains(row.task.parentId),
        )
        .length;
    final visible = issues
        ? data.rows
              .where(
                (r) =>
                    r.warnings.isNotEmpty ||
                    plan.duplicates.contains(r.task.id),
              )
              .toList()
        : data.rows;
    return Scaffold(
      appBar: AppBar(
        title: const Text('导入预览'),
        actions: [
          TextButton(
            onPressed: () {
              choice.mapColumns = true;
              Navigator.pop(context, choice);
            },
            child: const Text('列映射'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          itemCount: 1 + visible.length + data.issues.length,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '共 ${data.rows.length + data.issues.length} 条记录',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '重复 ${plan.duplicates.length} · 需确认 $warnings · 错误 ${data.issues.length}',
                    ),
                    const SizedBox(height: QhSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: choice.projectId ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '导入到'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('按原清单新建'),
                        ),
                        for (final p in widget.projects)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (s) =>
                          setState(() => choice.projectId = s == '' ? null : s),
                    ),
                    if (plan.duplicates
                        .difference(plan.matched.keys.toSet())
                        .isNotEmpty)
                      SwitchListTile.adaptive(
                        title: const Text('仍导入疑似重复项'),
                        value: choice.keepDuplicates,
                        onChanged: (v) =>
                            setState(() => choice.keepDuplicates = v),
                      ),
                    if (warnings > 0 ||
                        data.rows.any((r) => r.warnings.isNotEmpty))
                      SwitchListTile.adaptive(
                        title: const Text('接受列出的转换'),
                        value: choice.convert,
                        onChanged: (v) => setState(() => choice.convert = v),
                      ),
                    SwitchListTile.adaptive(
                      title: const Text('忽略全部提醒'),
                      subtitle: Text('${choice.mute ? 0 : alarms} 个任务设有提醒'),
                      value: choice.mute,
                      onChanged: (v) => setState(() => choice.mute = v),
                    ),
                    if (data.issues.isNotEmpty ||
                        warnings > 0 ||
                        plan.duplicates.isNotEmpty)
                      Wrap(
                        children: [
                          FilterChip(
                            label: const Text('仅看问题记录'),
                            selected: issues,
                            onSelected: (v) => setState(() => issues = v),
                          ),
                          if (data.issues.isNotEmpty)
                            TextButton(
                              onPressed: () async {
                                try {
                                  await const DocumentGateway().exportText(
                                    suggestedName: 'qinghui-issues.csv',
                                    content:
                                        '\ufeff问题\r\n${data.issues.map((s) => csvLine([s])).join("\r\n")}',
                                  );
                                } on Exception {
                                  if (context.mounted) {
                                    showQhMessage(
                                      ScaffoldMessenger.of(context),
                                      '保存失败',
                                    );
                                  }
                                }
                              },
                              child: const Text('保存问题清单'),
                            ),
                        ],
                      ),
                  ],
                ),
              );
            }
            if (i <= data.issues.length) {
              return ListTile(
                leading: const Icon(Symbols.error_rounded),
                title: Text(data.issues[i - 1]),
              );
            }
            final row = visible[i - 1 - data.issues.length], t = row.task;
            final duplicate = plan.duplicates.contains(t.id);
            return ListTile(
              title: Text(
                t.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  '第 ${row.line} 行',
                  if (row.project.isNotEmpty) row.project,
                  if (t.dueDate != null) isoDate(t.dueDate!),
                  if (t.dueTimeMinutes != null)
                    formatWallTime(t.dueTimeMinutes!),
                  if (t.completed) '已完成',
                  if (duplicate)
                    plan.matched.containsKey(t.id) ? '此前已导入' : '疑似重复',
                  ...row.warnings,
                ].join(' · '),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (blocked > 0) Text('$blocked 个子任务缺少父项，请调整选择'),
              Text(widget.destination),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: count == 0 || blocked > 0
                      ? null
                      : () => Navigator.pop(context, choice),
                  child: Text('导入 $count 项'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<Map<String, String>?> _mapColumns(
  BuildContext context,
  List<String> headers,
  Map<String, String> mapping, {
  bool unrecognized = false,
}) {
  final used = <String>{};
  final draft = Map<String, String>.of(mapping);
  for (final (i, h) in headers.indexed) {
    final c = TaskCsv.column(h);
    draft.putIfAbsent(
      '#$i',
      () => TaskCsv.columns.contains(c) && used.add(c) ? c : '',
    );
  }
  bool ready() {
    final selected = draft.entries
        .where((e) => e.key.startsWith('#') && e.value.isNotEmpty)
        .map((e) => e.value)
        .toList();
    final z = draft['@zone']?.trim() ?? '';
    return selected.contains('title') &&
        selected.toSet().length == selected.length &&
        (z.isEmpty || z == 'UTC' || isValidTimezoneId(z));
  }

  return showDialog<Map<String, String>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) {
        Widget field(String key, String title, Map<String, String> options) =>
            DropdownButtonFormField<String>(
              key: ValueKey('$key/${draft[key]}'),
              isExpanded: true,
              initialValue: draft[key] ?? '',
              decoration: InputDecoration(labelText: title),
              items: [
                for (final e in options.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => set(() => draft[key] = v ?? ''),
            );
        return AlertDialog(
          title: const Text('列映射'),
          scrollable: true,
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (unrecognized) const Text('未确认滴答备份版本，请按通用 CSV 核对列和数字优先级。'),
                field('@date', '日期格式', const {
                  '': '年/月/日',
                  'mdy': '月/日/年',
                  'dmy': '日/月/年',
                }),
                field('@priority', '数字优先级', const {
                  '': '自动识别',
                  'highFirst': '1 高、2 中、3 低',
                  'lowFirst': '1 低、2 中、3 高',
                  'dida': '1 低、3 中、5 高',
                }),
                TextFormField(
                  initialValue: draft['@zone'] ?? '',
                  decoration: InputDecoration(
                    labelText: '指定时区',
                    hintText: '默认使用文件时区',
                    errorText:
                        (draft['@zone'] ?? '').isEmpty ||
                            draft['@zone'] == 'UTC' ||
                            isValidTimezoneId(draft['@zone'])
                        ? null
                        : '请填写 IANA 时区',
                  ),
                  onChanged: (v) => set(() => draft['@zone'] = v.trim()),
                ),
                for (final (index, title) in headers.indexed)
                  field('#$index', '第 ${index + 1} 列 · $title', {
                    '': '忽略',
                    for (final c in TaskCsv.columns)
                      c:
                          TaskCsv.aliases.entries
                              .where(
                                (e) =>
                                    e.value == c && e.key.codeUnitAt(0) > 127,
                              )
                              .firstOrNull
                              ?.key ??
                          c,
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: ready() ? () => Navigator.pop(context, draft) : null,
              child: const Text('应用'),
            ),
          ],
        );
      },
    ),
  );
}

class _CalendarPreview extends StatefulWidget {
  const _CalendarPreview(this.file, this.comparison);
  final FileCalendar file;
  final CalendarComparison comparison;
  @override
  State<_CalendarPreview> createState() => _CalendarPreviewState();
}

class _CalendarPreviewState extends State<_CalendarPreview> {
  String name = '导入的日历';
  @override
  Widget build(BuildContext context) {
    final diff = widget.comparison;
    final overlap = diff.matched != null || diff.uncertain;
    return Scaffold(
      appBar: AppBar(title: const Text('日历预览')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            TextFormField(
              initialValue: name,
              decoration: const InputDecoration(labelText: '日历名称'),
              maxLength: 120,
              onChanged: (v) => setState(() => name = v.trim()),
            ),
            Text('${widget.file.count} 组日程 · 独立副本 · 不跟随来源更新'),
            if (diff.uncertain) const Text('本机没有旧日历匹配记录，另存后可能出现重复日程。'),
            if (diff.matched != null)
              ListTile(
                title: Text('与「${diff.matched!.name}」重叠'),
                subtitle: Text(
                  '新增 ${diff.added} · 相同 ${diff.same} · 变更 ${diff.changed} · 本文件缺少 ${diff.absent}',
                ),
                trailing: TextButton(
                  onPressed: () => Navigator.pop(context, ''),
                  child: const Text('查看原日历'),
                ),
              ),
            for (final issue in widget.file.issues.take(20)) Text(issue),
            for (final entry in widget.file.samples)
              ListTile(
                leading: const Icon(Symbols.event_rounded),
                title: Text(entry.name),
                subtitle: Text(entry.info),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: FilledButton(
            onPressed: name.isEmpty ? null : () => Navigator.pop(context, name),
            child: Text(overlap ? '另存为新日历' : '导入到本机'),
          ),
        ),
      ),
    );
  }
}
