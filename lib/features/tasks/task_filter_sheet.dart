// Task-filter form, options and confirmation footer.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

class _TaskFilterSheet extends StatefulWidget {
  const _TaskFilterSheet({
    required this.title,
    required this.initial,
    required this.inboxOnly,
    required this.fixedProjectId,
    required this.fixedCategoryId,
    required this.allowProject,
    required this.store,
    required this.organizer,
    this.searchView,
    this.limitToView = false,
    this.onSearchScope,
    this.collapsible = false,
  });

  final String title;
  final String? searchView;
  final bool limitToView;
  final ValueChanged<bool>? onSearchScope;
  final bool collapsible;
  final TaskFilterCriteria initial;
  final bool inboxOnly;
  final String? fixedProjectId;
  final String? fixedCategoryId;
  final bool allowProject;
  final TaskStoreState store;
  final OrganizerStoreState organizer;

  @override
  State<_TaskFilterSheet> createState() => _TaskFilterSheetState();
}

class _TaskFilterSheetState extends State<_TaskFilterSheet> {
  late String _projectId;
  late String _categoryId;
  late String _tagId;
  late String _priority;
  late TaskFilterDateScope _dateScope;
  late bool _includeCompleted;
  late bool _limitToView;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _projectId = widget.inboxOnly
        ? 'inbox'
        : widget.fixedProjectId ?? initial.projectId;
    _categoryId = widget.fixedCategoryId ?? initial.categoryId;
    _tagId = initial.tagId;
    _priority = initial.priority;
    _dateScope = initial.dateScope;
    _includeCompleted = initial.includeCompleted;
    _limitToView = widget.limitToView;
    _advanced =
        initial.includeCompleted ||
        initial.categoryId != TaskFilterCriteria.all ||
        initial.tagId != TaskFilterCriteria.all;
  }

  TaskFilterCriteria get _criteria => TaskFilterCriteria(
    projectId: _projectId,
    categoryId: _categoryId,
    tagId: _tagId,
    priority: _priority,
    dateScope: _dateScope,
    includeCompleted: _includeCompleted,
  );

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final tags = widget.organizer.tags
        .where(
          (tag) =>
              !tag.deleted &&
              (_projectId == TaskFilterCriteria.all ||
                  tag.projectId == _projectId),
        )
        .toList(growable: false);
    final projects = widget.store.projects;
    final categories = widget.store.categories;
    final actionsAtTop =
        QhAppearanceScope.layoutOf(context, 'actions', page: 'matrix') == 'top';
    Widget footer() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, color: palette.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _projectId = widget.inboxOnly
                        ? 'inbox'
                        : widget.fixedProjectId ?? TaskFilterCriteria.all;
                    _categoryId =
                        widget.fixedCategoryId ?? TaskFilterCriteria.all;
                    _tagId = TaskFilterCriteria.all;
                    _priority = TaskFilterCriteria.all;
                    _dateScope = TaskFilterDateScope.all;
                    _includeCompleted = false;
                    _limitToView = false;
                  }),
                  child: const Text('重置'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                const SizedBox(width: QhSpacing.xs),
                FilledButton(
                  onPressed: () {
                    widget.onSearchScope?.call(_limitToView);
                    Navigator.of(context).pop(_criteria);
                  },
                  child: const Text('应用'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return QhAppearancePage(
      page: 'matrix',
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.84,
          child: Column(
            children: [
              const SizedBox(height: QhSpacing.xs),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.xs,
                  QhSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭筛选',
                      autofocus: true,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Symbols.close_rounded),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: palette.line),
              if (actionsAtTop) footer(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.lg,
                    QhSpacing.md,
                    QhSpacing.lg,
                    QhSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.searchView != null) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilterChip(
                            key: const ValueKey('search-view-scope'),
                            showCheckmark: false,
                            label: Text('仅搜「${widget.searchView}」'),
                            selected: _limitToView,
                            onSelected: (v) => setState(() => _limitToView = v),
                          ),
                        ),
                        const SizedBox(height: QhSpacing.sm),
                      ],
                      if (widget.allowProject && !widget.inboxOnly) ...[
                        QhFilterSection(
                          title: '清单',
                          children: [
                            ChoiceChip(
                              label: const Text('全部'),
                              selected: _projectId == TaskFilterCriteria.all,
                              onSelected: (_) => setState(() {
                                _projectId = TaskFilterCriteria.all;
                                _tagId = TaskFilterCriteria.all;
                              }),
                            ),
                            for (final project in projects)
                              ChoiceChip(
                                label: Text(project.name),
                                selected: _projectId == project.id,
                                onSelected: (_) => setState(() {
                                  _projectId = project.id;
                                  if (_tagId != TaskFilterCriteria.all &&
                                      !widget.organizer.tags.any(
                                        (tag) =>
                                            tag.id == _tagId &&
                                            tag.projectId == project.id,
                                      )) {
                                    _tagId = TaskFilterCriteria.all;
                                  }
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      QhFilterSection(
                        title: '优先级',
                        children: [
                          ChoiceChip(
                            label: const Text('全部'),
                            selected: _priority == TaskFilterCriteria.all,
                            onSelected: (_) => setState(
                              () => _priority = TaskFilterCriteria.all,
                            ),
                          ),
                          for (final priority in TaskPriority.values)
                            ChoiceChip(
                              label: Text(priority.label),
                              selected: _priority == priority.wireValue,
                              onSelected: (_) => setState(
                                () => _priority = priority.wireValue,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      QhFilterSection(
                        title: '日期',
                        children: [
                          for (final scope in TaskFilterDateScope.values)
                            ChoiceChip(
                              label: Text(scope.label),
                              selected: _dateScope == scope,
                              onSelected: (_) =>
                                  setState(() => _dateScope = scope),
                            ),
                        ],
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      if (widget.collapsible)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _advanced = !_advanced),
                            icon: Icon(
                              _advanced
                                  ? Symbols.expand_less_rounded
                                  : Symbols.expand_more_rounded,
                            ),
                            label: const Text('更多条件'),
                          ),
                        ),
                      if (!widget.collapsible || _advanced) ...[
                        if (widget.fixedCategoryId == null) ...[
                          QhFilterSection(
                            title: '分类',
                            children: [
                              ChoiceChip(
                                label: const Text('全部'),
                                selected: _categoryId == TaskFilterCriteria.all,
                                onSelected: (_) => setState(
                                  () => _categoryId = TaskFilterCriteria.all,
                                ),
                              ),
                              for (final category in categories)
                                ChoiceChip(
                                  avatar: Text(category.icon),
                                  label: Text(category.name),
                                  selected: _categoryId == category.id,
                                  onSelected: (_) =>
                                      setState(() => _categoryId = category.id),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                        QhFilterSection(
                          title: '标签',
                          children: [
                            ChoiceChip(
                              label: const Text('全部'),
                              selected: _tagId == TaskFilterCriteria.all,
                              onSelected: (_) => setState(
                                () => _tagId = TaskFilterCriteria.all,
                              ),
                            ),
                            for (final tag in tags)
                              ChoiceChip(
                                label: Text('#${tag.name}'),
                                selected: _tagId == tag.id,
                                onSelected: (_) =>
                                    setState(() => _tagId = tag.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('显示已完成'),
                          value: _includeCompleted,
                          onChanged: (value) =>
                              setState(() => _includeCompleted = value),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!actionsAtTop) footer(),
            ],
          ),
        ),
      ),
    );
  }
}
