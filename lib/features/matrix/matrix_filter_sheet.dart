// Matrix filter model, controls and apply/cancel sheet.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'matrix_page.dart';

class _MatrixFilter {
  const _MatrixFilter({
    required this.categoryIds,
    required this.projectId,
    required this.tagId,
    required this.priority,
  });

  final Set<String> categoryIds;
  final String projectId;
  final String tagId;
  final String priority;
}

class _MatrixFilterSheet extends StatefulWidget {
  const _MatrixFilterSheet({
    required this.initial,
    required this.store,
    required this.organizer,
  });

  final _MatrixFilter initial;
  final TaskStoreState store;
  final OrganizerStoreState organizer;

  @override
  State<_MatrixFilterSheet> createState() => _MatrixFilterSheetState();
}

class _MatrixFilterSheetState extends State<_MatrixFilterSheet> {
  late Set<String> _categoryIds;
  late String _projectId;
  late String _tagId;
  late String _priority;

  @override
  void initState() {
    super.initState();
    _categoryIds = {...widget.initial.categoryIds};
    _projectId = widget.initial.projectId;
    _tagId = widget.initial.tagId;
    _priority = widget.initial.priority;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final order = QhAppearanceScope.orderOf(context, 'filter');
    final actionsAtTop =
        QhAppearanceScope.layoutOf(context, 'actions', page: 'matrix') == 'top';
    final tags = widget.organizer.tags
        .where(
          (tag) =>
              !tag.deleted &&
              (_projectId == '全部' || tag.projectId == _projectId),
        )
        .toList(growable: false);
    final tagLabels = qhTagOptionLabels(tags, widget.store.projects);
    if (_tagId != '全部' && !tags.any((tag) => tag.id == _tagId)) {
      _tagId = '全部';
    }
    final footer = Column(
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
                key: const ValueKey('matrix-filter-clear'),
                onPressed: () => setState(() {
                  _categoryIds = {};
                  _projectId = '全部';
                  _tagId = '全部';
                  _priority = '全部';
                }),
                child: const Text('清除筛选'),
              ),
              const Spacer(),
              FilledButton(
                key: const ValueKey('matrix-filter-apply'),
                onPressed: () => Navigator.of(context).pop(
                  _MatrixFilter(
                    categoryIds: {..._categoryIds},
                    projectId: _projectId,
                    tagId: _tagId,
                    priority: _priority,
                  ),
                ),
                child: const Text('应用'),
              ),
            ],
          ),
        ),
      ],
    );
    return QhAppearancePage(
      page: 'matrix',
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            key: const ValueKey('matrix-filter-sheet-root'),
            constraints: BoxConstraints(
              maxHeight: constraints.maxHeight * 0.84,
            ),
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.lg,
                      QhSpacing.sm,
                      QhSpacing.xs,
                      QhSpacing.xs,
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: QhControl.sheetHandleWidth,
                          height: QhControl.sheetHandleHeight,
                          decoration: BoxDecoration(
                            color: palette.line,
                            borderRadius: BorderRadius.circular(
                              QhControl.sheetHandleHeight / 2,
                            ),
                          ),
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '筛选',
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
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.line),
                  if (actionsAtTop) footer,
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(
                        QhSpacing.lg,
                        QhSpacing.md,
                        QhSpacing.lg,
                        QhSpacing.md,
                      ),
                      children: [
                        QhFilterSection(
                          title: '来源/分类',
                          children: [
                            ChoiceChip(
                              key: const ValueKey('matrix-filter-all'),
                              label: const Text('全部来源'),
                              selected: _categoryIds.isEmpty,
                              onSelected: (_) =>
                                  setState(() => _categoryIds = {}),
                            ),
                            for (final category in widget.store.categories)
                              ChoiceChip(
                                key: ValueKey(
                                  'matrix-filter-category-${category.id}',
                                ),
                                avatar: Text(category.icon),
                                label: Text(category.name),
                                selected: _categoryIds.contains(category.id),
                                onSelected: (_) => setState(() {
                                  if (_categoryIds.contains(category.id)) {
                                    _categoryIds.remove(category.id);
                                  } else {
                                    _categoryIds.add(category.id);
                                  }
                                  if (_categoryIds.length ==
                                      widget.store.categories.length) {
                                    _categoryIds = {};
                                  }
                                }),
                              ),
                          ],
                        ),
                        for (final slot in order) ...[
                          const SizedBox(height: QhSpacing.md),
                          switch (slot) {
                            'project' => QhFilterSection(
                              title: '清单',
                              children: [
                                ChoiceChip(
                                  label: const Text('全部清单'),
                                  selected: _projectId == '全部',
                                  onSelected: (_) => setState(() {
                                    _projectId = '全部';
                                    _tagId = '全部';
                                  }),
                                ),
                                for (final project in widget.store.projects)
                                  ChoiceChip(
                                    label: Text(project.name),
                                    selected: _projectId == project.id,
                                    onSelected: (_) => setState(() {
                                      _projectId = project.id;
                                      if (_tagId != '全部' &&
                                          !widget.organizer.tags.any(
                                            (tag) =>
                                                tag.id == _tagId &&
                                                tag.projectId == project.id,
                                          )) {
                                        _tagId = '全部';
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            'tag' when tags.isNotEmpty => QhFilterSection(
                              title: '标签',
                              children: [
                                ChoiceChip(
                                  label: const Text('全部标签'),
                                  selected: _tagId == '全部',
                                  onSelected: (_) =>
                                      setState(() => _tagId = '全部'),
                                ),
                                for (final tag in tags)
                                  ChoiceChip(
                                    label: Text(tagLabels[tag.id]!),
                                    selected: _tagId == tag.id,
                                    onSelected: (_) =>
                                        setState(() => _tagId = tag.id),
                                  ),
                              ],
                            ),
                            'priority' => QhFilterSection(
                              title: '优先级',
                              children: [
                                ChoiceChip(
                                  label: const Text('全部优先级'),
                                  selected: _priority == '全部',
                                  onSelected: (_) =>
                                      setState(() => _priority = '全部'),
                                ),
                                for (final priority in TaskPriority.values)
                                  ChoiceChip(
                                    avatar: priorityFlag(context, priority),
                                    showCheckmark: false,
                                    label: Text(priority.label),
                                    selected: _priority == priority.wireValue,
                                    onSelected: (_) => setState(
                                      () => _priority = priority.wireValue,
                                    ),
                                  ),
                              ],
                            ),
                            _ => const SizedBox.shrink(),
                          },
                        ],
                      ],
                    ),
                  ),
                  if (!actionsAtTop) footer,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
