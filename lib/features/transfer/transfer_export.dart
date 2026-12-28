// Export selection is independent of the visible task page. All serializers
// receive one snapshot and a filtered set, including effective occurrences.
// Cancellation leaves the filters and database untouched.
part of 'transfer_page.dart';

typedef _Output = ({String text, int count, int skipped, int expanded});
Future<_Output> _encode(
  ExportScope scope,
  List<Task> tasks,
  Map<String, String> projects,
  Map<String, List<String>> paths,
  Map<String, String> categories,
  Map<String, String> tagNames,
) => Isolate.run(() {
  final selected = scope.select(tasks);
  if (selected.tasks.isEmpty) throw const FormatException('没有符合条件的记录');
  final calendar = scope.calendar ? IcsCodec.exportPlan(selected.tasks) : null;
  final text =
      calendar?.text ??
      TaskCsv.encode(
        selected.tasks,
        projectNames: projects,
        folders: paths,
        categories: categories,
        tagNames: tagNames,
      );
  final count = scope.calendar
      ? RegExp(r'^BEGIN:VEVENT', multiLine: true).allMatches(text).length
      : selected.tasks.length;
  return (
    text: text,
    count: count,
    skipped: selected.skipped,
    expanded: selected.expanded + (calendar?.expanded ?? 0),
  );
});

class _ExportPage extends ConsumerStatefulWidget {
  const _ExportPage(this.calendar);
  final bool calendar;
  @override
  ConsumerState<_ExportPage> createState() => _ExportState();
}

class _ExportState extends ConsumerState<_ExportPage> {
  late bool completed = !widget.calendar;
  late bool cancelled = !widget.calendar;
  bool archived = false, trash = false, undated = true, busy = false;
  String? fileId;
  final excluded = <String>{};
  DateTimeRange? dates;
  String message = '';
  Future<void> _save() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final store = ref.read(transferStoreProvider), repo = store.tasks;
      final lease = repo.ledger.lease;
      final _Output output;
      if (fileId != null) {
        final file = store.files.firstWhere((f) => f.id == fileId);
        output = (
          text: file.content,
          count: RegExp(
            r'^BEGIN:VEVENT',
            multiLine: true,
          ).allMatches(file.content).length,
          skipped: 0,
          expanded: 0,
        );
      } else {
        final snapshot = repo.runInTransaction(() {
          final projects = repo
              .listProjects(includeArchived: archived)
              .where((p) => !excluded.contains(p.id));
          final folders = {for (final f in repo.listProjectFolders()) f.id: f};
          List<String> path(String folder) {
            final names = <String>[], seen = <String>{};
            while (folders.containsKey(folder) && seen.add(folder)) {
              final row = folders[folder]!;
              names.add(row.name);
              folder = row.parentId;
            }
            return names.reversed.toList();
          }

          return (
            tasks: repo.listAllForBackup(),
            tagNames: {for (final tag in repo.listTags()) tag.id: tag.name},
            names: {for (final p in projects) p.id: p.name},
            folders: {for (final p in projects) p.id: path(p.folderId)},
            categories: {for (final c in repo.listCategories()) c.id: c.name},
          );
        });
        final scope = ExportScope(
          projects: snapshot.names.keys.toSet(),
          completed: completed,
          cancelled: cancelled,
          trash: trash,
          calendar: widget.calendar,
          from: dates?.start,
          to: dates?.end,
          undated: undated,
        );
        output = await _encode(
          scope,
          snapshot.tasks,
          snapshot.names,
          snapshot.folders,
          snapshot.categories,
          snapshot.tagNames,
        );
      }
      if (!mounted || lease != repo.ledger.lease) return;
      final ext = widget.calendar ? 'ics' : 'csv';
      final name = 'qinghui-${isoDate(DateTime.now())}.$ext';
      final ok = await _confirm(
        context,
        '保存 ${output.count} ${widget.calendar ? "个日程" : "个任务"}？',
        '跳过 ${output.skipped} 项，单独展开 ${output.expanded} 次。${widget.calendar ? "日历仅保留日程，不含任务层级、完成历史和通知。" : "其他软件可能无法还原重复和提醒。"}\n\n请妥善保管，文件可能包含私人内容。',
        '选择位置',
      );
      if (!ok || !mounted || lease != repo.ledger.lease) return;
      final path = await const DocumentGateway().exportText(
        suggestedName: name,
        content: output.text,
      );
      if (mounted && lease == repo.ledger.lease) {
        setState(
          () => message = path == null
              ? '已取消保存'
              : '已保存 ${output.count} 项 · $name',
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => message = e.message);
    } on DocumentGatewayException catch (e) {
      if (mounted) setState(() => message = e.message);
    } on Object {
      if (mounted) setState(() => message = '导出失败，请检查文件位置或缩小范围');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final files = ref.watch(fileCalendarsProvider);
    final projects = [
      ...store.projects,
      if (archived) ...store.archivedProjects,
    ];
    Widget toggle(String title, bool value, ValueChanged<bool> change) =>
        SwitchListTile.adaptive(
          title: Text(title),
          value: value,
          onChanged: (v) => setState(() => change(v)),
        );
    return Scaffold(
      appBar: AppBar(title: Text(widget.calendar ? '导出日历' : '导出任务')),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(QhSpacing.md),
            children: [
              if (widget.calendar && files.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: fileId ?? '',
                  decoration: const InputDecoration(labelText: '日程来源'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(value: '', child: Text('清辉任务')),
                    for (final f in files)
                      DropdownMenuItem(value: f.id, child: Text(f.name)),
                  ],
                  onChanged: (v) => setState(() => fileId = v == '' ? null : v),
                ),
              if (fileId == null) ...[
                ListTile(
                  title: const Text('日期范围'),
                  subtitle: Text(
                    dates == null
                        ? '全部日期'
                        : '${isoDate(dates!.start)} 至 ${isoDate(dates!.end)}',
                  ),
                  trailing: dates == null
                      ? const Icon(Symbols.chevron_right_rounded)
                      : IconButton(
                          tooltip: '清除日期',
                          icon: const Icon(Symbols.close_rounded),
                          onPressed: () => setState(() => dates = null),
                        ),
                  onTap: () async {
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2199),
                      initialDateRange: dates,
                    );
                    if (mounted && range != null) setState(() => dates = range);
                  },
                ),
                if (!widget.calendar)
                  toggle('包含无排程任务', undated, (v) => undated = v),
                toggle('包含已完成', completed, (v) => completed = v),
                toggle('包含已取消', cancelled, (v) => cancelled = v),
                toggle('包含归档清单', archived, (v) => archived = v),
                if (!widget.calendar) toggle('包含最近删除', trash, (v) => trash = v),
                ListTile(
                  title: const Text('选择清单'),
                  trailing: TextButton(
                    onPressed: () => setState(() {
                      if (projects.every((p) => !excluded.contains(p.id))) {
                        excluded.addAll(projects.map((p) => p.id));
                      } else {
                        excluded.clear();
                      }
                    }),
                    child: Text(
                      projects.every((p) => !excluded.contains(p.id))
                          ? '全不选'
                          : '全选',
                    ),
                  ),
                ),
                for (final p in projects)
                  CheckboxListTile(
                    title: Text(p.name),
                    value: !excluded.contains(p.id),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        excluded.remove(p.id);
                      } else {
                        excluded.add(p.id);
                      }
                    }),
                  ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) const LinearProgressIndicator(),
              if (message.isNotEmpty)
                Semantics(liveRegion: true, child: Text(message)),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : _save,
                  child: Text(widget.calendar ? '导出 ICS' : '导出 CSV'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
