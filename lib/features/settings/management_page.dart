// Management pages for projects, folders, categories, tags and saved filters.
// All mutations go through OrganizerController/repository transaction paths
// so local metadata and sync outbox records stay consistent.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';

const _managementColors = <(String, String)>[
  ('蓝', '#4D6EF5'),
  ('绿', '#27AE60'),
  ('橙', '#E67E22'),
  ('紫', '#8E44AD'),
  ('红', '#E74C3C'),
  ('青', '#16A085'),
  ('灰', '#64748B'),
  ('金', '#D35400'),
];

enum _ManagementSection { projects, folders, filters, categories, tags }

const _visibleManagementSections = <_ManagementSection>[
  _ManagementSection.projects,
  _ManagementSection.filters,
  _ManagementSection.categories,
  _ManagementSection.tags,
];

class ProjectsPage extends ConsumerStatefulWidget {
  const ProjectsPage({super.key});

  @override
  ConsumerState<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends ConsumerState<ProjectsPage> {
  _ManagementSection _section = _ManagementSection.projects;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final projects = [...store.projects, ...store.archivedProjects]
      ..sort((left, right) {
        final order = left.sortOrder.compareTo(right.sortOrder);
        return order != 0 ? order : left.name.compareTo(right.name);
      });
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('管理'),
        actions: [
          IconButton(
            tooltip: _newActionLabel(_section),
            onPressed: () => _openNew(context, projects, organizer),
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
                vertical: QhSpacing.xs,
              ),
              children: [
                for (final section in _visibleManagementSections)
                  Padding(
                    padding: const EdgeInsets.only(right: QhSpacing.xs),
                    child: ChoiceChip(
                      label: Text(_sectionLabel(section)),
                      selected: _section == section,
                      onSelected: (_) => setState(() => _section = section),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: QhPalette.of(context).line),
          Expanded(
            child: switch (_section) {
              _ManagementSection.projects => _ProjectSection(
                projects: projects,
                folders: organizer.folders,
              ),
              _ManagementSection.folders => _FolderSection(
                folders: organizer.folders,
                projects: store.projects,
              ),
              _ManagementSection.filters => _FilterSection(
                filters: organizer.filters,
                projects: projects,
                categories: store.categories,
                tags: organizer.tags,
                ref: ref,
              ),
              _ManagementSection.categories => _CategorySection(
                categories: store.categories,
                tasks: store.tasks,
                ref: ref,
              ),
              _ManagementSection.tags => _TagSection(
                projects: projects,
                organizer: organizer,
                tasks: store.tasks,
                ref: ref,
              ),
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openNew(
    BuildContext context,
    List<TaskProject> projects,
    OrganizerStoreState organizer,
  ) async {
    switch (_section) {
      case _ManagementSection.projects:
        await showProjectEditorDialog(context, ref);
      case _ManagementSection.folders:
        await showDialog<void>(
          context: context,
          builder: (_) =>
              _FolderEditorDialog(ref: ref, folders: organizer.folders),
        );
      case _ManagementSection.filters:
        await showDialog<void>(
          context: context,
          builder: (_) => _FilterEditorDialog(
            ref: ref,
            projects: projects,
            categories: ref.read(taskControllerProvider).categories,
            tags: organizer.tags,
          ),
        );
      case _ManagementSection.categories:
        await showDialog<void>(
          context: context,
          builder: (_) => _CategoryEditorDialog(ref: ref),
        );
      case _ManagementSection.tags:
        if (projects.isEmpty) return;
        final initial = projects.firstWhere(
          (project) => project.id != 'inbox' && !project.archived,
          orElse: () => projects.first,
        );
        await showDialog<void>(
          context: context,
          builder: (_) => _TagEditorDialog(
            ref: ref,
            projects: projects.where((project) => !project.archived).toList(),
            initialProjectId: initial.id,
          ),
        );
    }
  }
}

String _newActionLabel(_ManagementSection section) {
  return switch (section) {
    _ManagementSection.projects => '新建清单',
    _ManagementSection.folders => '新建文件夹',
    _ManagementSection.filters => '新建筛选器',
    _ManagementSection.categories => '新建分类',
    _ManagementSection.tags => '新建标签',
  };
}

String _sectionLabel(_ManagementSection section) {
  return switch (section) {
    _ManagementSection.projects => '清单',
    _ManagementSection.folders => '文件夹',
    _ManagementSection.filters => '筛选器',
    _ManagementSection.categories => '分类',
    _ManagementSection.tags => '标签',
  };
}

class _ProjectSection extends ConsumerWidget {
  const _ProjectSection({required this.projects, required this.folders});

  final List<TaskProject> projects;
  final List<ProjectFolder> folders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = projects
        .where((project) => project.id != 'inbox' && !project.archived)
        .toList(growable: false);
    final archived = projects
        .where((project) => project.id != 'inbox' && project.archived)
        .toList(growable: false);
    if (active.isEmpty && archived.isEmpty) {
      return QhEmptyState(
        icon: Symbols.folder_open_rounded,
        title: '还没有自定义清单',
        message: '点右上角新建清单，用清单把不同方向的任务分开。',
        action: FilledButton.icon(
          onPressed: () => showProjectEditorDialog(context, ref),
          icon: const Icon(Symbols.add_rounded, size: 18),
          label: const Text('新建清单'),
        ),
      );
    }
    final folderNames = {for (final folder in folders) folder.id: folder.name};
    return ListView(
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
              folderName: folderNames[project.folderId],
              onEdit: () =>
                  showProjectEditorDialog(context, ref, project: project),
              onArchiveToggle: () => _toggleArchive(context, ref, project),
            ),
        ],
        if (archived.isNotEmpty) ...[
          if (active.isNotEmpty) const SizedBox(height: QhSpacing.lg),
          Text('已归档', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: QhSpacing.xs),
          for (final project in archived)
            _ProjectCard(
              project: project,
              folderName: folderNames[project.folderId],
              onEdit: () =>
                  showProjectEditorDialog(context, ref, project: project),
              onArchiveToggle: () => _toggleArchive(context, ref, project),
            ),
        ],
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.folderName,
    required this.onEdit,
    required this.onArchiveToggle,
  });

  final TaskProject project;
  final String? folderName;
  final VoidCallback onEdit;
  final VoidCallback onArchiveToggle;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(project.color);
    final details = [
      if (project.archived) '已归档 · 任务仍保留',
      if (folderName != null && folderName!.isNotEmpty) '文件夹：$folderName',
    ];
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
        subtitle: details.isEmpty
            ? null
            : Text(
                details.join(' · '),
                style: TextStyle(color: palette.mutedStrong),
              ),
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

class _FolderSection extends ConsumerWidget {
  const _FolderSection({required this.folders, required this.projects});

  final List<ProjectFolder> folders;
  final List<TaskProject> projects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (folders.isEmpty) {
      return QhEmptyState(
        icon: Symbols.create_new_folder_rounded,
        title: '还没有文件夹',
        message: '文件夹用于整理清单，不会改动清单里的任务。',
        action: FilledButton.icon(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _FolderEditorDialog(ref: ref, folders: folders),
          ),
          icon: const Icon(Symbols.add_rounded, size: 18),
          label: const Text('新建文件夹'),
        ),
      );
    }
    final byId = {for (final folder in folders) folder.id: folder};
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.xxl,
      ),
      itemCount: folders.length,
      separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
      itemBuilder: (context, index) {
        final folder = folders[index];
        final parent = byId[folder.parentId]?.name;
        final count = projects
            .where((project) => project.folderId == folder.id)
            .length;
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Text(folder.icon, style: const TextStyle(fontSize: 24)),
            title: Text(folder.name),
            subtitle: Text(
              [if (parent != null) '上级：$parent', '$count 个清单'].join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '编辑文件夹',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _FolderEditorDialog(
                      ref: ref,
                      folders: folders,
                      folder: folder,
                    ),
                  ),
                  icon: const Icon(Symbols.edit_rounded),
                ),
                IconButton(
                  tooltip: '删除文件夹',
                  onPressed: () => _confirmDeleteFolder(context, ref, folder),
                  icon: const Icon(Symbols.delete_outline_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({
    required this.filters,
    required this.projects,
    required this.categories,
    required this.tags,
    required this.ref,
  });

  final List<SavedTaskFilter> filters;
  final List<TaskProject> projects;
  final List<TaskCategory> categories;
  final List<TaskTag> tags;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final hidden = ref.watch(appPreferencesProvider).hiddenFilterKeys;
    final systemFilters = <(String, String)>[
      ('system:all', '所有任务'),
      ('system:inbox', '收集箱'),
      ('system:today', '今天'),
      ('system:upcoming', '未来 7 天'),
      ('system:completed', '已完成'),
      for (final category in categories)
        ('category:${category.id}', category.name),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.xxl,
      ),
      children: [
        Text(
          '开关控制侧栏显示，关闭后可在这里重新打开。',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: QhPalette.of(context).mutedStrong,
          ),
        ),
        const SizedBox(height: QhSpacing.sm),
        Text('系统筛选器', style: Theme.of(context).textTheme.titleMedium),
        for (final (key, title) in systemFilters)
          SwitchListTile(
            key: ValueKey('filter-visible-$key'),
            contentPadding: EdgeInsets.zero,
            title: Text(title),
            value: !hidden.contains(key),
            onChanged: (value) => ref
                .read(appPreferencesProvider.notifier)
                .setFilterVisible(key, value),
          ),
        const SizedBox(height: QhSpacing.sm),
        Text('自定义筛选器', style: Theme.of(context).textTheme.titleMedium),
        if (filters.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: QhSpacing.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _FilterEditorDialog(
                    ref: ref,
                    projects: projects,
                    categories: categories,
                    tags: tags,
                  ),
                ),
                icon: const Icon(Symbols.add_rounded, size: 18),
                label: const Text('新建筛选器'),
              ),
            ),
          ),
        for (final filter in filters) ...[
          const SizedBox(height: QhSpacing.xs),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Symbols.filter_alt_rounded),
              title: Text(filter.name),
              subtitle: Text(
                _criteriaSummary(
                  filter.criteria,
                  projects: projects,
                  categories: categories,
                  tags: tags,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    key: ValueKey('filter-visible-custom:${filter.id}'),
                    value: !hidden.contains('custom:${filter.id}'),
                    onChanged: (value) => ref
                        .read(appPreferencesProvider.notifier)
                        .setFilterVisible('custom:${filter.id}', value),
                  ),
                  IconButton(
                    tooltip: '编辑筛选器',
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _FilterEditorDialog(
                        ref: ref,
                        projects: projects,
                        categories: categories,
                        tags: tags,
                        filter: filter,
                      ),
                    ),
                    icon: const Icon(Symbols.edit_rounded),
                  ),
                  IconButton(
                    tooltip: '删除筛选器',
                    onPressed: () => _confirmDeleteFilter(context, ref, filter),
                    icon: const Icon(Symbols.delete_outline_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.categories,
    required this.tasks,
    required this.ref,
  });

  final List<TaskCategory> categories;
  final List<Task> tasks;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.xxl,
      ),
      itemCount: categories.length,
      separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
      itemBuilder: (context, index) {
        final category = categories[index];
        final count = tasks
            .where((task) => task.categoryId == category.id && !task.completed)
            .length;
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colorFromHex(category.color).withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Text(
                category.icon.isEmpty ? '📌' : category.icon,
                style: const TextStyle(fontSize: 19),
              ),
            ),
            title: Text(category.name),
            subtitle: Text('$count 项待完成'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '编辑分类',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        _CategoryEditorDialog(ref: ref, category: category),
                  ),
                  icon: const Icon(Symbols.edit_rounded),
                ),
                IconButton(
                  tooltip: '删除分类',
                  onPressed: () =>
                      _confirmDeleteCategory(context, ref, category, count),
                  icon: const Icon(Symbols.delete_outline_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TagSection extends StatelessWidget {
  const _TagSection({
    required this.projects,
    required this.organizer,
    required this.tasks,
    required this.ref,
  });

  final List<TaskProject> projects;
  final OrganizerStoreState organizer;
  final List<Task> tasks;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final visibleProjects = projects.where((project) => !project.archived);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.xxl,
      ),
      children: [
        for (final project in visibleProjects) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: QhSpacing.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    project.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _TagEditorDialog(
                      ref: ref,
                      projects: visibleProjects.toList(growable: false),
                      initialProjectId: project.id,
                    ),
                  ),
                  icon: const Icon(Symbols.add_rounded, size: 18),
                  label: const Text('新建标签'),
                ),
              ],
            ),
          ),
          for (final tag in organizer.tags.where(
            (tag) => tag.projectId == project.id && !tag.deleted,
          ))
            Card(
              margin: const EdgeInsets.only(bottom: QhSpacing.xs),
              child: ListTile(
                leading: Icon(
                  Symbols.tag_rounded,
                  color: colorFromHex(tag.color),
                ),
                title: Text('#${tag.name}'),
                subtitle: Text(
                  '${tasks.where((task) => task.labels.contains(tag.id)).length} 项使用',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '编辑标签',
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _TagEditorDialog(
                          ref: ref,
                          projects: visibleProjects.toList(growable: false),
                          initialProjectId: project.id,
                          tag: tag,
                        ),
                      ),
                      icon: const Icon(Symbols.edit_rounded),
                    ),
                    IconButton(
                      tooltip: '删除标签',
                      onPressed: () => _confirmDeleteTag(context, ref, tag),
                      icon: const Icon(Symbols.delete_outline_rounded),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

String _criteriaSummary(
  TaskFilterCriteria criteria, {
  required List<TaskProject> projects,
  required List<TaskCategory> categories,
  required List<TaskTag> tags,
}) {
  String nameOf(List<dynamic> items, String id, String Function(dynamic) name) {
    if (id == TaskFilterCriteria.all) return '全部';
    for (final item in items) {
      if (item.id == id) return name(item);
    }
    return id;
  }

  final parts = <String>[
    if (criteria.projectId != TaskFilterCriteria.all)
      '清单 ${nameOf(projects, criteria.projectId, (item) => (item as TaskProject).name)}',
    if (criteria.categoryId != TaskFilterCriteria.all)
      '分类 ${nameOf(categories, criteria.categoryId, (item) => (item as TaskCategory).name)}',
    if (criteria.tagId != TaskFilterCriteria.all)
      '#${nameOf(tags, criteria.tagId, (item) => (item as TaskTag).name)}',
    if (criteria.priority != TaskFilterCriteria.all)
      '优先级 ${TaskPriority.fromWire(criteria.priority).label}',
    if (criteria.dateScope != TaskFilterDateScope.all) criteria.dateScope.label,
    if (criteria.includeCompleted) '显示已完成',
  ];
  return parts.isEmpty ? '全部任务' : parts.join(' · ');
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

Future<void> _confirmDeleteFolder(
  BuildContext context,
  WidgetRef ref,
  ProjectFolder folder,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除文件夹？'),
      content: Text('“${folder.name}”中的清单和子文件夹会移到上一级，任务不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteFolder(folder.id);
  }
}

Future<void> _confirmDeleteFilter(
  BuildContext context,
  WidgetRef ref,
  SavedTaskFilter filter,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除筛选器？'),
      content: Text('将删除“${filter.name}”并同步删除状态，任务不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteFilter(filter.id);
    ref
        .read(appPreferencesProvider.notifier)
        .setFilterVisible('custom:${filter.id}', true);
  }
}

Future<void> _confirmDeleteCategory(
  BuildContext context,
  WidgetRef ref,
  TaskCategory category,
  int usage,
) async {
  if (usage > 0) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('暂时不能删除'),
        content: Text('还有 $usage 项待完成任务使用“${category.name}”，请先调整分类。'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除分类？'),
      content: Text('将删除“${category.name}”并同步到其他设备。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    ref.read(taskControllerProvider.notifier).deleteCategory(category.id);
    ref
        .read(appPreferencesProvider.notifier)
        .setFilterVisible('category:${category.id}', true);
  } on Exception catch (error) {
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), error.toString());
    }
  }
}

Future<void> _confirmDeleteTag(
  BuildContext context,
  WidgetRef ref,
  TaskTag tag,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除标签？'),
      content: Text('将删除 #${tag.name}，任务本身不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteTag(tag.id);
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

class _ProjectEditorDialog extends ConsumerStatefulWidget {
  const _ProjectEditorDialog({required this.ref, this.project});

  final WidgetRef ref;
  final TaskProject? project;

  @override
  ConsumerState<_ProjectEditorDialog> createState() =>
      _ProjectEditorDialogState();
}

class _ProjectEditorDialogState extends ConsumerState<_ProjectEditorDialog> {
  late final TextEditingController _nameController;
  late String _selectedColor;
  late String _folderId;
  late bool _archived;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final project = widget.project;
    _nameController = TextEditingController(text: project?.name ?? '');
    _selectedColor = project?.color ?? _managementColors.first.$2;
    _folderId = project?.folderId ?? '';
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
      final controller = ref.read(taskControllerProvider.notifier);
      final project = widget.project;
      if (project == null) {
        controller.createProject(
          name,
          color: _selectedColor,
          folderId: _folderId,
        );
      } else {
        controller.updateProject(
          project.id,
          name: name,
          color: _selectedColor,
          archived: _archived,
          folderId: _folderId,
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
    final folders = ref.watch(organizerControllerProvider).folders;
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
            DropdownButtonFormField<String>(
              initialValue: folders.any((folder) => folder.id == _folderId)
                  ? _folderId
                  : '',
              decoration: const InputDecoration(labelText: '所在文件夹'),
              items: [
                const DropdownMenuItem(value: '', child: Text('不放入文件夹')),
                for (final folder in folders)
                  DropdownMenuItem(
                    value: folder.id,
                    child: Text('${folder.icon} ${folder.name}'),
                  ),
              ],
              onChanged: (value) => setState(() => _folderId = value ?? ''),
            ),
            const SizedBox(height: QhSpacing.md),
            Text('清单颜色', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: QhSpacing.xs),
            Wrap(
              spacing: QhSpacing.xs,
              runSpacing: QhSpacing.xs,
              children: [
                for (final entry in _managementColors)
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
                if (!_managementColors.any(
                  (entry) => entry.$2 == _selectedColor,
                ))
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

class _FolderEditorDialog extends ConsumerStatefulWidget {
  const _FolderEditorDialog({
    required this.ref,
    required this.folders,
    this.folder,
  });

  final WidgetRef ref;
  final List<ProjectFolder> folders;
  final ProjectFolder? folder;

  @override
  ConsumerState<_FolderEditorDialog> createState() =>
      _FolderEditorDialogState();
}

class _FolderEditorDialogState extends ConsumerState<_FolderEditorDialog> {
  late final TextEditingController _nameController;
  late String _parentId;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.folder?.name ?? '');
    _parentId = widget.folder?.parentId ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      ref
          .read(organizerControllerProvider.notifier)
          .saveFolder(
            id: widget.folder?.id,
            name: _nameController.text,
            parentId: _parentId,
          );
      Navigator.of(context).pop();
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final parentOptions = widget.folders.where(
      (folder) => folder.id != widget.folder?.id,
    );
    return AlertDialog(
      title: Text(widget.folder == null ? '新建文件夹' : '编辑文件夹'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(hintText: '文件夹名称'),
          ),
          const SizedBox(height: QhSpacing.md),
          DropdownButtonFormField<String>(
            initialValue: parentOptions.any((folder) => folder.id == _parentId)
                ? _parentId
                : '',
            decoration: const InputDecoration(labelText: '上级文件夹'),
            items: [
              const DropdownMenuItem(value: '', child: Text('顶层')),
              for (final folder in parentOptions)
                DropdownMenuItem(value: folder.id, child: Text(folder.name)),
            ],
            onChanged: (value) => setState(() => _parentId = value ?? ''),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                _error,
                style: TextStyle(color: QhPalette.of(context).highRed),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

class _FilterEditorDialog extends ConsumerStatefulWidget {
  const _FilterEditorDialog({
    required this.ref,
    required this.projects,
    required this.categories,
    required this.tags,
    this.filter,
  });

  final WidgetRef ref;
  final List<TaskProject> projects;
  final List<TaskCategory> categories;
  final List<TaskTag> tags;
  final SavedTaskFilter? filter;

  @override
  ConsumerState<_FilterEditorDialog> createState() =>
      _FilterEditorDialogState();
}

class _FilterEditorDialogState extends ConsumerState<_FilterEditorDialog> {
  late final TextEditingController _nameController;
  late String _projectId;
  late String _categoryId;
  late String _tagId;
  late String _priority;
  late TaskFilterDateScope _dateScope;
  late bool _includeCompleted;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final criteria = widget.filter?.criteria ?? const TaskFilterCriteria();
    _nameController = TextEditingController(text: widget.filter?.name ?? '');
    _projectId = criteria.projectId;
    _categoryId = criteria.categoryId;
    _tagId = criteria.tagId;
    _priority = criteria.priority;
    _dateScope = criteria.dateScope;
    _includeCompleted = criteria.includeCompleted;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      ref
          .read(organizerControllerProvider.notifier)
          .saveFilter(
            id: widget.filter?.id,
            name: _nameController.text,
            criteria: TaskFilterCriteria(
              projectId: _projectId,
              categoryId: _categoryId,
              tagId: _tagId,
              priority: _priority,
              dateScope: _dateScope,
              includeCompleted: _includeCompleted,
            ),
          );
      Navigator.of(context).pop();
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableProjects = widget.projects
        .where((project) => !project.archived || project.id == _projectId)
        .toList(growable: false);
    final availableTags = widget.tags
        .where(
          (tag) =>
              !tag.deleted &&
              (_projectId == TaskFilterCriteria.all ||
                  tag.projectId == _projectId),
        )
        .toList(growable: false);
    return AlertDialog(
      title: Text(widget.filter == null ? '新建筛选器' : '编辑筛选器'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(hintText: '筛选器名称'),
              ),
              const SizedBox(height: QhSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _projectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '清单'),
                items: [
                  const DropdownMenuItem(
                    value: TaskFilterCriteria.all,
                    child: Text('全部清单'),
                  ),
                  for (final project in availableProjects)
                    DropdownMenuItem(
                      value: project.id,
                      child: Text(project.name),
                    ),
                ],
                onChanged: (value) {
                  final next = value ?? TaskFilterCriteria.all;
                  setState(() {
                    _projectId = next;
                    if (_tagId != TaskFilterCriteria.all &&
                        !availableTags.any((tag) => tag.id == _tagId)) {
                      _tagId = TaskFilterCriteria.all;
                    }
                  });
                },
              ),
              const SizedBox(height: QhSpacing.xs),
              DropdownButtonFormField<String>(
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '分类'),
                items: [
                  const DropdownMenuItem(
                    value: TaskFilterCriteria.all,
                    child: Text('全部分类'),
                  ),
                  for (final category in widget.categories)
                    DropdownMenuItem(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (value) => setState(
                  () => _categoryId = value ?? TaskFilterCriteria.all,
                ),
              ),
              const SizedBox(height: QhSpacing.xs),
              DropdownButtonFormField<String>(
                initialValue: availableTags.any((tag) => tag.id == _tagId)
                    ? _tagId
                    : TaskFilterCriteria.all,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '标签'),
                items: [
                  const DropdownMenuItem(
                    value: TaskFilterCriteria.all,
                    child: Text('全部标签'),
                  ),
                  for (final tag in availableTags)
                    DropdownMenuItem(
                      value: tag.id,
                      child: Text('#${tag.name}'),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _tagId = value ?? TaskFilterCriteria.all),
              ),
              const SizedBox(height: QhSpacing.xs),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: '优先级'),
                items: [
                  const DropdownMenuItem(
                    value: TaskFilterCriteria.all,
                    child: Text('全部优先级'),
                  ),
                  for (final priority in TaskPriority.values)
                    DropdownMenuItem(
                      value: priority.wireValue,
                      child: Text(priority.label),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _priority = value ?? TaskFilterCriteria.all),
              ),
              const SizedBox(height: QhSpacing.sm),
              Wrap(
                spacing: QhSpacing.xs,
                runSpacing: QhSpacing.xs,
                children: [
                  for (final scope in TaskFilterDateScope.values)
                    ChoiceChip(
                      label: Text(scope.label),
                      selected: _dateScope == scope,
                      onSelected: (_) => setState(() => _dateScope = scope),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('显示已完成'),
                value: _includeCompleted,
                onChanged: (value) => setState(() => _includeCompleted = value),
              ),
              if (_error.isNotEmpty)
                Text(
                  _error,
                  style: TextStyle(color: QhPalette.of(context).highRed),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

class _CategoryEditorDialog extends ConsumerStatefulWidget {
  const _CategoryEditorDialog({required this.ref, this.category});

  final WidgetRef ref;
  final TaskCategory? category;

  @override
  ConsumerState<_CategoryEditorDialog> createState() =>
      _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends ConsumerState<_CategoryEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _iconController;
  late String _color;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
    _iconController = TextEditingController(
      text: widget.category?.icon ?? '📌',
    );
    _color = widget.category?.color ?? _managementColors.first.$2;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final controller = ref.read(taskControllerProvider.notifier);
      final category = widget.category;
      if (category == null) {
        controller.createCategory(
          name: _nameController.text,
          color: _color,
          icon: _iconController.text,
        );
      } else {
        controller.updateCategory(
          category.id,
          name: _nameController.text,
          color: _color,
          icon: _iconController.text,
        );
      }
      Navigator.of(context).pop();
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.category == null ? '新建分类' : '编辑分类'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '分类名称'),
            ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              controller: _iconController,
              decoration: const InputDecoration(labelText: '图标'),
            ),
            const SizedBox(height: QhSpacing.sm),
            Wrap(
              spacing: QhSpacing.xs,
              runSpacing: QhSpacing.xs,
              children: [
                for (final entry in _managementColors)
                  ChoiceChip(
                    avatar: CircleAvatar(
                      radius: 7,
                      backgroundColor: colorFromHex(entry.$2),
                    ),
                    label: Text(entry.$1),
                    selected: _color == entry.$2,
                    onSelected: (_) => setState(() => _color = entry.$2),
                  ),
              ],
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.sm),
                child: Text(
                  _error,
                  style: TextStyle(color: QhPalette.of(context).highRed),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

class _TagEditorDialog extends ConsumerStatefulWidget {
  const _TagEditorDialog({
    required this.ref,
    required this.projects,
    required this.initialProjectId,
    this.tag,
  });

  final WidgetRef ref;
  final List<TaskProject> projects;
  final String initialProjectId;
  final TaskTag? tag;

  @override
  ConsumerState<_TagEditorDialog> createState() => _TagEditorDialogState();
}

class _TagEditorDialogState extends ConsumerState<_TagEditorDialog> {
  late final TextEditingController _nameController;
  late String _projectId;
  late String _color;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.tag?.name ?? '');
    _projectId = widget.tag?.projectId ?? widget.initialProjectId;
    _color = widget.tag?.color ?? _managementColors.first.$2;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    try {
      ref
          .read(organizerControllerProvider.notifier)
          .saveTag(
            id: widget.tag?.id,
            projectId: _projectId,
            name: _nameController.text,
            color: _color,
          );
      Navigator.of(context).pop();
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.tag == null ? '新建标签' : '编辑标签'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.tag == null)
              DropdownButtonFormField<String>(
                initialValue: _projectId,
                decoration: const InputDecoration(labelText: '所属清单'),
                items: [
                  for (final project in widget.projects)
                    DropdownMenuItem(
                      value: project.id,
                      child: Text(project.name),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _projectId = value ?? _projectId),
              )
            else
              TextFormField(
                initialValue: widget.projects
                    .where((project) => project.id == _projectId)
                    .map((project) => project.name)
                    .firstOrNull,
                enabled: false,
                decoration: const InputDecoration(labelText: '所属清单'),
              ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '标签名称'),
            ),
            const SizedBox(height: QhSpacing.sm),
            Wrap(
              spacing: QhSpacing.xs,
              runSpacing: QhSpacing.xs,
              children: [
                for (final entry in _managementColors)
                  ChoiceChip(
                    avatar: CircleAvatar(
                      radius: 7,
                      backgroundColor: colorFromHex(entry.$2),
                    ),
                    label: Text(entry.$1),
                    selected: _color == entry.$2,
                    onSelected: (_) => setState(() => _color = entry.$2),
                  ),
              ],
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.sm),
                child: Text(
                  _error,
                  style: TextStyle(color: QhPalette.of(context).highRed),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
