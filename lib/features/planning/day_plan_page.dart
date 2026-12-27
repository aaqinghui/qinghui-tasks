// Edits the plan for today using the original date as the occurrence key.
// A date picked by the user is a display date. Moving a single occurrence
// must not create a new identity or replace a second occurrence on that day.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/day_plan.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/recurrence.dart';

class DayPlanPage extends ConsumerStatefulWidget {
  const DayPlanPage({super.key});

  @override
  ConsumerState<DayPlanPage> createState() => _DayPlanPageState();
}

class _DayPlanPageState extends ConsumerState<DayPlanPage> {
  late final DateTime _date;
  final _searchController = TextEditingController();
  var _selected = <DayPlanItem>[];
  var _query = '';
  String? _message;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _date = dateOnly(DateTime.now());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _selected = List.of(
      ref.read(organizerControllerProvider).dayPlanFor(_date),
    );
    _initialized = true;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _add(DayPlanItem item) {
    if (_selected.contains(item)) {
      setState(() => _message = '这项任务已经在今天的安排里');
      return;
    }
    if (_selected.length >= 500) {
      setState(() => _message = '每天最多安排 500 项');
      return;
    }
    setState(() {
      _selected = [..._selected, item];
      _message = null;
    });
  }

  Future<void> _pickOccurrence(Task task) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final current = ref
        .read(taskControllerProvider)
        .tasks
        .where((item) => item.id == task.id)
        .firstOrNull;
    if (current == null) return;
    final candidates = RecurrenceProjector.projectRange(
      [current],
      start: picked,
      end: picked,
    ).where((item) => item.isOpen && item.occurrenceDate != null).toList();
    if (candidates.isEmpty) {
      setState(() => _message = '这一天没有可安排的重复实例');
      return;
    }
    final selected = candidates.length == 1
        ? candidates.single
        : await showDialog<Task>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('选择本次任务'),
              children: [
                for (final candidate in candidates)
                  ListTile(
                    title: Text(candidate.title),
                    subtitle: Text('原日期 ${candidate.occurrenceDate}'),
                    onTap: () => Navigator.of(context).pop(candidate),
                  ),
              ],
            ),
          );
    if (selected == null || !mounted) return;
    _add(DayPlanItem(taskId: task.id, occurrenceDate: selected.occurrenceDate));
  }

  void _move(int index, int destination) {
    if (destination < 0 || destination >= _selected.length) return;
    setState(() {
      final next = List<DayPlanItem>.of(_selected);
      final item = next.removeAt(index);
      next.insert(destination, item);
      _selected = next;
      _message = null;
    });
  }

  void _save() {
    ref
        .read(organizerControllerProvider.notifier)
        .saveDayPlan(_date, _selected);
    showQhMessage(
      ScaffoldMessenger.of(context),
      _selected.isEmpty ? '已清空今日安排' : '今日安排已保存',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final taskStore = ref.watch(taskControllerProvider);
    ref.watch(organizerControllerProvider);
    final palette = QhPalette.of(context);
    final resolved = resolveDayPlanTasks(
      items: _selected,
      tasks: taskStore.tasks,
      date: _date,
    );
    final resolvedByKey = {
      for (final task in resolved)
        '${task.id}:${task.occurrenceDate ?? ''}': task,
    };
    final selectedOrdinary = {
      for (final item in _selected)
        if (item.occurrenceDate == null) item.taskId,
    };
    final validProjects = {
      for (final project in taskStore.projects) project.id: project,
    };
    final normalizedQuery = _query.trim().toLowerCase();
    final candidates = taskStore.tasks
        .where((task) {
          if (!task.isOpen ||
              !validProjects.containsKey(task.projectId) ||
              selectedOrdinary.contains(task.id)) {
            return false;
          }
          if (normalizedQuery.isEmpty) return true;
          return task.title.toLowerCase().contains(normalizedQuery) ||
              validProjects[task.projectId]!.name.toLowerCase().contains(
                normalizedQuery,
              );
        })
        .toList(growable: false);
    final byProject = <String, List<Task>>{};
    for (final task in candidates) {
      (byProject[task.projectId] ??= []).add(task);
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('安排今天'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.xs,
                QhSpacing.md,
                QhSpacing.xl,
              ),
              children: [
                Text(
                  taskDateLabel(_date, _date),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: QhSpacing.xs),
                    child: Text(
                      _message!,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.highRed),
                    ),
                  ),
                if (_selected.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      top: QhSpacing.lg,
                      bottom: QhSpacing.xs,
                    ),
                    child: Text(
                      '已安排 · ${_selected.length}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  for (var index = 0; index < _selected.length; index++)
                    _SelectedPlanRow(
                      index: index,
                      count: _selected.length,
                      item: _selected[index],
                      title:
                          resolvedByKey[_selected[index].key]?.title ?? '任务不可用',
                      onUp: () => _move(index, index - 1),
                      onDown: () => _move(index, index + 1),
                      onRemove: () {
                        final removed = _selected[index];
                        setState(() {
                          _selected = _selected
                              .where((item) => item != removed)
                              .toList();
                          _message = null;
                        });
                      },
                    ),
                ],
                Padding(
                  padding: const EdgeInsets.only(
                    top: QhSpacing.lg,
                    bottom: QhSpacing.xs,
                  ),
                  child: Text(
                    '挑选任务',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: '搜索任务或清单',
                    prefixIcon: Icon(Symbols.search_rounded),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
                if (candidates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: QhSpacing.md),
                    child: Text(
                      '没有可加入的任务',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ),
                for (final project in taskStore.projects)
                  if (byProject[project.id]?.isNotEmpty == true) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: QhSpacing.md,
                        bottom: QhSpacing.xs,
                      ),
                      child: Text(
                        project.name,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    ),
                    for (final task in byProject[project.id]!)
                      Padding(
                        padding: const EdgeInsets.only(bottom: QhSpacing.xs),
                        child: Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(QhRadii.md),
                          child: ListTile(
                            title: Text(task.title),
                            trailing: Icon(
                              task.repeats
                                  ? Symbols.repeat_rounded
                                  : Symbols.add_rounded,
                              color: palette.primary,
                            ),
                            onTap: () => task.repeats
                                ? _pickOccurrence(task)
                                : _add(DayPlanItem(taskId: task.id)),
                          ),
                        ),
                      ),
                  ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.md,
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('day-plan-save'),
                onPressed: _save,
                child: const Text('保存安排'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedPlanRow extends StatelessWidget {
  const _SelectedPlanRow({
    required this.index,
    required this.count,
    required this.item,
    required this.title,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final int index;
  final int count;
  final DayPlanItem item;
  final String title;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.xs),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${index + 1}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: palette.mutedStrong),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.bodyLarge),
                    if (item.occurrenceDate != null)
                      Text(
                        '原日期 ${item.occurrenceDate}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '上移$title',
                onPressed: index > 0 ? onUp : null,
                icon: const Icon(Symbols.arrow_upward_rounded),
              ),
              IconButton(
                tooltip: '下移$title',
                onPressed: index < count - 1 ? onDown : null,
                icon: const Icon(Symbols.arrow_downward_rounded),
              ),
              IconButton(
                tooltip: '移出$title',
                onPressed: onRemove,
                icon: const Icon(Symbols.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
