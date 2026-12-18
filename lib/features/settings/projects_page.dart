import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';

const _projectColors = <(String, String)>[
  ('蓝', '#4D6EF5'),
  ('绿', '#27AE60'),
  ('橙', '#E67E22'),
  ('紫', '#8E44AD'),
  ('红', '#E74C3C'),
  ('青', '#16A085'),
  ('灰', '#64748B'),
  ('金', '#D35400'),
];

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final active = store.projects
        .where((project) => project.id != 'inbox')
        .toList(growable: false);
    final archived = store.archivedProjects
        .where((project) => project.id != 'inbox')
        .toList(growable: false);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('清单管理'),
        actions: [
          IconButton(
            tooltip: '新建清单',
            onPressed: () => showProjectEditorDialog(context, ref),
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: active.isEmpty && archived.isEmpty
          ? QhEmptyState(
              icon: Symbols.folder_open_rounded,
              title: '还没有自定义清单',
              message: '点右上角新建清单，用清单把不同方向的任务分开。',
              action: FilledButton.icon(
                onPressed: () => showProjectEditorDialog(context, ref),
                icon: const Icon(Symbols.add_rounded, size: 18),
                label: const Text('新建清单'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
              children: [
                if (active.isNotEmpty) ...[
                  Text('我的清单', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: QhSpacing.xs),
                  for (final project in active)
                    _ProjectCard(
                      project: project,
                      onEdit: () => showProjectEditorDialog(
                        context,
                        ref,
                        project: project,
                      ),
                      onArchiveToggle: () =>
                          _toggleArchive(context, ref, project),
                    ),
                ],
                if (archived.isNotEmpty) ...[
                  if (active.isNotEmpty) const SizedBox(height: QhSpacing.lg),
                  Text('已归档', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: QhSpacing.xs),
                  for (final project in archived)
                    _ProjectCard(
                      project: project,
                      onEdit: () => showProjectEditorDialog(
                        context,
                        ref,
                        project: project,
                      ),
                      onArchiveToggle: () =>
                          _toggleArchive(context, ref, project),
                    ),
                ],
              ],
            ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.onEdit,
    required this.onArchiveToggle,
  });

  final TaskProject project;
  final VoidCallback onEdit;
  final VoidCallback onArchiveToggle;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(project.color);
    return Card(
      margin: const EdgeInsets.only(bottom: QhSpacing.xs),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(QhRadii.sm),
          ),
          child: Icon(Symbols.folder_rounded, color: color),
        ),
        title: Text(project.name),
        subtitle: project.archived
            ? Text('已归档 · 任务仍保留', style: TextStyle(color: palette.mutedStrong))
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(onPressed: onEdit, child: const Text('编辑')),
            TextButton(
              onPressed: onArchiveToggle,
              child: Text(project.archived ? '恢复' : '归档'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _toggleArchive(
  BuildContext context,
  WidgetRef ref,
  TaskProject project,
) async {
  if (project.archived) {
    try {
      ref
          .read(taskControllerProvider.notifier)
          .updateProject(project.id, archived: false);
      if (context.mounted) {
        showQhMessage(ScaffoldMessenger.of(context), '已恢复“${project.name}”');
      }
    } on Exception catch (error) {
      if (context.mounted) {
        showQhMessage(ScaffoldMessenger.of(context), error.toString());
      }
    }
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('归档清单？'),
      content: Text('“${project.name}”会从侧栏隐藏，任务仍会保留，之后可以恢复。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('归档'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    ref
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), '已归档“${project.name}”');
    }
  } on Exception catch (error) {
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), error.toString());
    }
  }
}

Future<void> showProjectEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  TaskProject? project,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ProjectEditorDialog(ref: ref, project: project),
  );
}

class _ProjectEditorDialog extends StatefulWidget {
  const _ProjectEditorDialog({required this.ref, this.project});

  final WidgetRef ref;
  final TaskProject? project;

  @override
  State<_ProjectEditorDialog> createState() => _ProjectEditorDialogState();
}

class _ProjectEditorDialogState extends State<_ProjectEditorDialog> {
  late final TextEditingController _nameController;
  late String _selectedColor;
  late bool _archived;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final project = widget.project;
    _nameController = TextEditingController(text: project?.name ?? '');
    _selectedColor = project?.color ?? _projectColors.first.$2;
    _archived = project?.archived ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    try {
      final controller = widget.ref.read(taskControllerProvider.notifier);
      final project = widget.project;
      if (project == null) {
        controller.createProject(name, color: _selectedColor);
      } else {
        controller.updateProject(
          project.id,
          name: name,
          color: _selectedColor,
          archived: _archived,
        );
      }
      Navigator.of(context).pop();
    } on Exception catch (exception) {
      setState(() => _error = exception.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    return AlertDialog(
      title: Text(project == null ? '新建清单' : '编辑清单'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(hintText: '清单名称'),
            ),
            const SizedBox(height: QhSpacing.md),
            Text('清单颜色', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: QhSpacing.xs),
            Wrap(
              spacing: QhSpacing.xs,
              runSpacing: QhSpacing.xs,
              children: [
                for (final entry in _projectColors)
                  ChoiceChip(
                    avatar: CircleAvatar(
                      radius: 7,
                      backgroundColor: colorFromHex(entry.$2),
                    ),
                    label: Text(entry.$1),
                    selected: _selectedColor == entry.$2,
                    onSelected: (_) =>
                        setState(() => _selectedColor = entry.$2),
                  ),
                if (!_projectColors.any((entry) => entry.$2 == _selectedColor))
                  ChoiceChip(
                    avatar: CircleAvatar(
                      radius: 7,
                      backgroundColor: colorFromHex(_selectedColor),
                    ),
                    label: const Text('当前'),
                    selected: true,
                    onSelected: (_) {},
                  ),
              ],
            ),
            if (project != null) ...[
              const SizedBox(height: QhSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('归档清单'),
                subtitle: const Text('从侧栏隐藏，任务仍会保留'),
                value: _archived,
                onChanged: (value) => setState(() => _archived = value),
              ),
            ],
            if (_error.isNotEmpty) ...[
              const SizedBox(height: QhSpacing.xs),
              Text(
                _error,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: QhPalette.of(context).highRed,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(project == null ? '创建' : '保存'),
        ),
      ],
    );
  }
}
