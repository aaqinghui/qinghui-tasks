// Editor dialogs for lists, folders, filters, categories and tags.
// Management sections launch these forms; the controllers own all saves.
// Keep form validation and focus handling independent of section rendering.
part of 'management_page.dart';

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
          folderId: _folderId == project.folderId ? null : _folderId,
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
            QhChoiceField(
              label: '所在文件夹',
              value: folders.any((f) => f.id == _folderId) ? _folderId : '',
              choices: {
                '': '不放入文件夹',
                for (final f in folders) f.id: '${f.icon} ${f.name}',
              },
              onChanged: (v) => setState(() => _folderId = v),
              shortMenu: false,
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
              QhSwitchTile(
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
            icon: widget.folder?.icon ?? '📂',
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
          QhChoiceField(
            label: '上级文件夹',
            value: parentOptions.any((f) => f.id == _parentId) ? _parentId : '',
            choices: {'': '顶层', for (final f in parentOptions) f.id: f.name},
            onChanged: (v) => setState(() => _parentId = v),
            shortMenu: false,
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

Future<void> _showSavedFilter(
  BuildContext context,
  WidgetRef ref,
  List<TaskProject> projects,
  List<TaskCategory> categories,
  List<TaskTag> tags, [
  SavedTaskFilter? filter,
]) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    sheetAnimationStyle: qhSheetMotion(context),
    builder: (_) => _FilterEditorDialog(
      ref: ref,
      projects: projects,
      categories: categories,
      tags: tags,
      filter: filter,
    ),
  );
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
    final projectsById = {for (final p in widget.projects) p.id: p};
    final categoriesById = {for (final c in widget.categories) c.id: c};
    final tagsById = {for (final t in availableTags) t.id: t};
    final palette = QhPalette.of(context);
    return SizedBox(
      key: const ValueKey('saved-filter-sheet'),
      height: MediaQuery.sizeOf(context).height * QhControl.filterHeightRatio,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: QhSpacing.sm),
            Container(
              width: QhControl.sheetHandleWidth,
              height: QhControl.sheetHandleHeight,
              decoration: BoxDecoration(
                color: palette.line,
                borderRadius: BorderRadius.circular(QhRadii.pill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  Expanded(
                    child: Text(
                      widget.filter == null ? '新建筛选器' : '编辑筛选器',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(onPressed: _save, child: const Text('保存')),
                ],
              ),
            ),
            const Divider(height: 1),
            if (_error.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Text(_error, style: TextStyle(color: palette.highRed)),
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(QhSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(hintText: '筛选器名称'),
                      ),
                      const SizedBox(height: QhSpacing.sm),
                      QhChoiceField(
                        label: '清单',
                        value: _projectId,
                        active: _projectId != TaskFilterCriteria.all,
                        leading: (id) => projectsById[id] == null
                            ? null
                            : qhColorDot(projectsById[id]!.color),
                        choices: {
                          TaskFilterCriteria.all: '全部清单',
                          for (final p in availableProjects) p.id: p.name,
                        },
                        onChanged: (v) => setState(() {
                          _projectId = v;
                          if (v != TaskFilterCriteria.all &&
                              !widget.tags.any(
                                (t) =>
                                    !t.deleted &&
                                    t.id == _tagId &&
                                    t.projectId == v,
                              )) {
                            _tagId = TaskFilterCriteria.all;
                          }
                        }),
                        shortMenu: false,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      QhChoiceField(
                        label: '分类',
                        value: _categoryId,
                        active: _categoryId != TaskFilterCriteria.all,
                        leading: (id) {
                          final category = categoriesById[id];
                          if (category == null) return null;
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              qhColorDot(category.color),
                              const SizedBox(width: QhSpacing.xxs),
                              SizedBox(
                                width: QhControl.settingsIconTile,
                                child: Text(
                                  category.icon,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  semanticsLabel: category.icon,
                                ),
                              ),
                            ],
                          );
                        },
                        choices: {
                          TaskFilterCriteria.all: '全部分类',
                          for (final c in widget.categories) c.id: c.name,
                        },
                        onChanged: (v) => setState(() => _categoryId = v),
                        shortMenu: false,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      QhChoiceField(
                        label: '标签',
                        active: _tagId != TaskFilterCriteria.all,
                        leading: (id) => tagsById[id] == null
                            ? null
                            : qhColorDot(tagsById[id]!.color),
                        subtitle: (id) => _projectId == TaskFilterCriteria.all
                            ? projectsById[tagsById[id]?.projectId]?.name
                            : null,
                        value: _tagId,
                        missingLabel: '标签已删除',
                        choices: {
                          TaskFilterCriteria.all: '全部标签',
                          for (final t in availableTags) t.id: '#${t.name}',
                        },
                        onChanged: (v) => setState(() => _tagId = v),
                        shortMenu: false,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      QhPriorityChoices(
                        value: _priority,
                        onChanged: (v) => setState(() => _priority = v),
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      QhDateChoices(
                        value: _dateScope,
                        onChanged: (v) => setState(() => _dateScope = v),
                      ),
                      QhSwitchTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('显示已完成'),
                        value: _includeCompleted,
                        onChanged: (value) =>
                            setState(() => _includeCompleted = value),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
              QhChoiceField(
                label: '所属清单',
                value: _projectId,
                choices: {for (final p in widget.projects) p.id: p.name},
                onChanged: (v) => setState(() => _projectId = v),
                shortMenu: false,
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
