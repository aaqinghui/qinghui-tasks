import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/services/list_template.dart';

Future<void> showSaveProjectTemplateDialog(
  BuildContext context,
  WidgetRef ref,
  String projectId,
) async {
  final store = ref.read(taskControllerProvider);
  final project = store.project(projectId);
  final projectTasks = store.tasks.where(
    (task) => task.projectId == projectId && !task.completed,
  );
  final defaultBase = ListTemplateService.baseDateFor(
    projectTasks,
    DateTime.now(),
  );
  final nameController = TextEditingController(text: '${project.name}模板');
  var baseDate = defaultBase;
  final result = await showDialog<({String name, DateTime baseDate})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('保存为模板'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('template-name-input'),
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '模板名称'),
            ),
            const SizedBox(height: QhSpacing.md),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Symbols.calendar_month_rounded),
              title: const Text('基准日'),
              subtitle: Text(
                '${baseDate.year}年${baseDate.month}月${baseDate.day}日',
              ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: baseDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setDialogState(() => baseDate = picked);
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              dialogContext,
            ).pop((name: nameController.text.trim(), baseDate: baseDate)),
            child: const Text('保存模板'),
          ),
        ],
      ),
    ),
  );
  nameController.dispose();
  if (result == null) return;
  try {
    ref
        .read(organizerControllerProvider.notifier)
        .captureProjectTemplate(
          projectId: projectId,
          name: result.name,
          baseDate: result.baseDate,
        );
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), '已保存模板“${result.name}”');
    }
  } on Exception catch (error) {
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), error.toString());
    }
  }
}

class ListTemplatesPage extends ConsumerWidget {
  const ListTemplatesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final organizer = ref.watch(organizerControllerProvider);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('清单模板'),
      ),
      body: organizer.templates.isEmpty
          ? const QhEmptyState(
              icon: Symbols.folder_copy_rounded,
              title: '还没有模板',
              message: '在清单页的更多菜单中，把当前清单保存为可复用模板。',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
              itemCount: organizer.templates.length,
              separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
              itemBuilder: (context, index) {
                final template = organizer.templates[index];
                final items = template.data['items'];
                final count = items is List ? items.length : 0;
                return Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  child: ListTile(
                    leading: Icon(
                      Symbols.folder_copy_rounded,
                      color: palette.primary,
                    ),
                    title: Text(template.data['name'] as String? ?? '未命名模板'),
                    subtitle: Text('$count 项任务'),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => _applyTemplate(context, ref, template),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _applyTemplate(
    BuildContext context,
    WidgetRef ref,
    OrganizerDocument template,
  ) async {
    final nameController = TextEditingController(
      text: template.data['name'] as String? ?? '新清单',
    );
    var baseDate = DateTime.now();
    final result = await showDialog<({String name, DateTime baseDate})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('套用模板'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: '新清单名称'),
              ),
              const SizedBox(height: QhSpacing.md),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Symbols.calendar_month_rounded),
                title: const Text('基准日'),
                subtitle: Text(
                  '${baseDate.year}年${baseDate.month}月${baseDate.day}日',
                ),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: dialogContext,
                    initialDate: baseDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setDialogState(() => baseDate = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(
                dialogContext,
              ).pop((name: nameController.text.trim(), baseDate: baseDate)),
              child: const Text('创建清单'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    if (result == null || !context.mounted) return;
    try {
      final project = ref
          .read(organizerControllerProvider.notifier)
          .applyTemplate(
            template.id,
            projectName: result.name,
            baseDate: result.baseDate,
          );
      ref
          .read(taskLocationProvider.notifier)
          .select(TaskLocation.project(project.id));
      if (context.mounted) context.go('/');
    } on Exception catch (error) {
      if (context.mounted) {
        showQhMessage(ScaffoldMessenger.of(context), error.toString());
      }
    }
  }
}
