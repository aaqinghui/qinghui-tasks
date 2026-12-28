import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import 'task_delete_confirmation.dart';
import 'task_editor_sheet.dart';
import 'task_row.dart';

class CompletedArchivePage extends ConsumerWidget {
  const CompletedArchivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final palette = QhPalette.of(context);
    final order = QhAppearanceScope.orderOf(context, 'archive');
    final today = dateOnly(DateTime.now());
    final tagNamesByProject = <String, Map<String, String>>{};
    for (final tag in organizer.tags) {
      if (tag.deleted) continue;
      (tagNamesByProject[tag.projectId] ??= {})[tag.id] = tag.name;
    }
    final weekStart = addCalendarDays(today, -(today.weekday - 1));
    final completed =
        store.tasks
            .where((task) => task.completed && !task.deleted && !task.purged)
            .toList(growable: false)
          ..sort((left, right) {
            final a = left.completedAt, b = right.completedAt;
            if (a == null && b == null) return left.id.compareTo(right.id);
            if (a == null) return 1;
            if (b == null) return -1;
            return b.compareTo(a);
          });
    final thisWeek = <Task>[];
    final earlier = <Task>[];
    final undated = <Task>[];
    for (final task in completed) {
      final timestamp = task.completedAt?.toLocal();
      if (timestamp == null) {
        undated.add(task);
        continue;
      }
      (dateOnly(timestamp).isBefore(weekStart) ? earlier : thisWeek).add(task);
    }

    void toggle(Task task) {
      ref.read(taskControllerProvider.notifier).setCompleted(task.id, false);
      showQhMessage(
        ScaffoldMessenger.of(context),
        '已恢复“${task.title}”',
        actionLabel: '撤销',
        onAction: () {
          ref.read(taskControllerProvider.notifier).setCompleted(task.id, true);
        },
      );
    }

    void deleteNow(Task task) {
      ref.read(taskControllerProvider.notifier).moveToTrash(task.id);
      showQhMessage(
        ScaffoldMessenger.of(context),
        '已删除“${task.title}”',
        actionLabel: '撤销',
        onAction: () {
          ref
              .read(taskControllerProvider.notifier)
              .restoreFromTrash(task.id, projectId: task.projectId);
        },
      );
    }

    Future<void> confirmDelete(Task task) async {
      if (await confirmTaskDeletion(context, task) && context.mounted) {
        deleteNow(task);
      }
    }

    Future<void> showActions(Task task) {
      return showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.sm,
              QhSpacing.xs,
              QhSpacing.sm,
              QhSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    QhSpacing.xs,
                    QhSpacing.md,
                    QhSpacing.sm,
                  ),
                  child: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  leading: Icon(Symbols.undo_rounded, color: palette.primary),
                  title: const Text('恢复未完成'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    toggle(task);
                  },
                ),
                ListTile(
                  leading: const Icon(Symbols.edit_rounded),
                  title: const Text('编辑任务'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showTaskEntry(context, task);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Symbols.delete_outline_rounded,
                    color: palette.highRed,
                  ),
                  title: Text(
                    task.repeats ? '删除重复系列' : '删除任务',
                    style: TextStyle(color: palette.highRed),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    confirmDelete(task);
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget section(String title, List<Task> tasks) {
      if (tasks.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QhGroupHeading(
            title: title,
            count: tasks.length,
            dotColor: palette.green,
          ),
          QhSectionCard(
            margin: EdgeInsets.zero,
            showDividers: false,
            children: [
              for (final task in tasks)
                TaskRow(
                  key: ValueKey('archive-${task.id}'),
                  task: task,
                  category: store.category(task.categoryId),
                  today: today,
                  tagNames:
                      tagNamesByProject[task.projectId] ??
                      const <String, String>{},
                  onTap: () => showTaskEntry(context, task),
                  onToggle: () => toggle(task),
                  onDelete: () => confirmDelete(task),
                  onLongPress: () => showActions(task),
                  showDate: true,
                ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('已完成'),
      ),
      body: completed.isEmpty
          ? const QhEmptyState(
              icon: Symbols.task_alt_rounded,
              title: '还没有已完成任务',
              message: '完成任务后会自动收纳到这里',
            )
          : ColoredBox(
              color: palette.surface,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  0,
                  QhSpacing.md,
                  QhSpacing.xxl,
                ),
                children: [
                  for (final slot in order)
                    if (slot == 'current')
                      section('本周', thisWeek)
                    else
                      section('更早', earlier),
                  if (undated.isNotEmpty) section('时间未知', undated),
                ],
              ),
            ),
    );
  }
}
