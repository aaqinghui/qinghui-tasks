import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../application/navigation_controller.dart';
import '../application/task_controller.dart';
import '../design/generated/qh_tokens.dart';
import '../design/qh_theme.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';
import '../features/assistant/assistant_page.dart';
import '../features/calendar/calendar_page.dart';
import '../features/matrix/matrix_page.dart';
import '../features/settings/settings_home_page.dart';
import '../features/tasks/quick_add_sheet.dart';
import '../features/tasks/task_page.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(mainTabProvider);
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    const pages = [
      TaskPage(),
      MatrixPage(),
      CalendarPage(),
      SettingsHomePage(),
      AssistantPage(),
    ];
    return Scaffold(
      drawer: const _QinghuiDrawer(),
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: tab.index, children: pages),
      ),
      floatingActionButton: switch (tab) {
        MainTab.tasks => FloatingActionButton(
          tooltip: '添加任务',
          onPressed: () => showQuickAddSheet(context),
          child: const Icon(Symbols.add_rounded),
        ),
        MainTab.calendar => FloatingActionButton(
          tooltip: '添加日程',
          onPressed: () {
            final now = DateTime.now();
            showQuickAddSheet(
              context,
              initialText: '${now.year}年${now.month}月${now.day}日 ',
            );
          },
          child: const Icon(Symbols.add_rounded),
        ),
        _ => null,
      },
      bottomNavigationBar: keyboardVisible
          ? null
          : NavigationBar(
              selectedIndex: tab.index,
              onDestinationSelected: (index) {
                ref
                    .read(mainTabProvider.notifier)
                    .select(MainTab.values[index]);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Symbols.task_alt_rounded),
                  selectedIcon: Icon(Symbols.task_alt_rounded),
                  label: '任务',
                ),
                NavigationDestination(
                  icon: Icon(Symbols.grid_view_rounded),
                  selectedIcon: Icon(Symbols.grid_view_rounded),
                  label: '矩阵',
                ),
                NavigationDestination(
                  icon: Icon(Symbols.calendar_month_rounded),
                  selectedIcon: Icon(Symbols.calendar_month_rounded),
                  label: '日历',
                ),
                NavigationDestination(
                  icon: Icon(Symbols.person_rounded),
                  selectedIcon: Icon(Symbols.person_rounded),
                  label: '我的',
                ),
                NavigationDestination(
                  icon: Icon(Symbols.auto_awesome_rounded),
                  selectedIcon: Icon(Symbols.auto_awesome_rounded),
                  label: '助手',
                ),
              ],
            ),
    );
  }
}

class _QinghuiDrawer extends ConsumerWidget {
  const _QinghuiDrawer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final location = ref.watch(taskLocationProvider);
    final palette = QhPalette.of(context);
    final today = dateOnly(DateTime.now());
    final todayCount = store.tasks
        .where(
          (task) =>
              task.isOpen &&
              task.dueDate != null &&
              !dateOnly(task.dueDate!).isAfter(today),
        )
        .length;
    final inboxCount = store.tasks
        .where((task) => task.isOpen && task.projectId == 'inbox')
        .length;
    final upcomingCount = store.tasks
        .where(
          (task) =>
              task.isOpen &&
              task.dueDate != null &&
              task.dueDate!.isAfter(today) &&
              !task.dueDate!.isAfter(today.add(const Duration(days: 7))),
        )
        .length;
    void select(TaskLocation next) {
      ref.read(taskLocationProvider.notifier).select(next);
      ref.read(mainTabProvider.notifier).select(MainTab.tasks);
      Navigator.of(context).pop();
    }

    return Drawer(
      width: 312,
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.lg,
                QhSpacing.lg,
                QhSpacing.lg,
                QhSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: palette.primary,
                      borderRadius: BorderRadius.circular(QhRadii.md),
                    ),
                    child: const Icon(
                      Symbols.task_alt_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: QhSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '清辉清单',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '本地优先 · 离线可用',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
                children: [
                  _DrawerEntry(
                    icon: Symbols.today_rounded,
                    label: '今天',
                    count: todayCount,
                    selected: location.view == TaskView.today,
                    onTap: () => select(const TaskLocation.today()),
                  ),
                  _DrawerEntry(
                    icon: Symbols.inbox_rounded,
                    label: '收集箱',
                    count: inboxCount,
                    selected: location.view == TaskView.inbox,
                    onTap: () => select(const TaskLocation.inbox()),
                  ),
                  _DrawerEntry(
                    icon: Symbols.upcoming_rounded,
                    label: '未来7天',
                    count: upcomingCount,
                    selected: location.view == TaskView.upcoming,
                    onTap: () => select(const TaskLocation.upcoming()),
                  ),
                  _DrawerEntry(
                    icon: Symbols.all_inbox_rounded,
                    label: '所有任务',
                    selected: location.view == TaskView.all,
                    onTap: () => select(const TaskLocation.all()),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.lg,
                      QhSpacing.md,
                      QhSpacing.xs,
                      QhSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '我的清单',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                        ),
                        IconButton(
                          tooltip: '新建清单',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            final project = await _createProject(context, ref);
                            if (project != null && context.mounted) {
                              select(TaskLocation.project(project.id));
                            }
                          },
                          icon: const Icon(Symbols.add_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                  for (final project in store.projects.where(
                    (project) => project.id != 'inbox',
                  ))
                    _DrawerEntry(
                      icon: Symbols.folder_rounded,
                      label: project.name,
                      selected:
                          location.view == TaskView.project &&
                          location.projectId == project.id,
                      onTap: () => select(TaskLocation.project(project.id)),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            ListTile(
              leading: const Icon(Symbols.settings_rounded),
              title: const Text('设置'),
              onTap: () {
                ref.read(mainTabProvider.notifier).select(MainTab.mine);
                Navigator.of(context).pop();
              },
            ),
            const SizedBox(height: QhSpacing.xs),
          ],
        ),
      ),
    );
  }
}

Future<TaskProject?> _createProject(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('新建清单'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: '清单名称'),
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: const Text('创建'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name == null || name.isEmpty) return null;
  try {
    return ref.read(taskControllerProvider.notifier).createProject(name);
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已有同名清单')));
    }
    return null;
  }
}

class _DrawerEntry extends StatelessWidget {
  const _DrawerEntry({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: QhSpacing.sm,
        vertical: 2,
      ),
      child: Material(
        color: selected ? palette.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.button),
        child: ListTile(
          dense: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(QhRadii.button),
          ),
          leading: Icon(
            icon,
            color: selected ? palette.primary : palette.mutedStrong,
          ),
          title: Text(
            label,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: selected ? palette.primary : palette.ink,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          trailing: count == 0
              ? null
              : Text(
                  '$count',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: selected ? palette.primary : palette.mutedStrong,
                  ),
                ),
          onTap: onTap,
        ),
      ),
    );
  }
}
