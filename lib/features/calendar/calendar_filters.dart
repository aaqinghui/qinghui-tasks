// Calendar filter dialog and persistence for user display preferences.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarFilters on _CalendarPageState {
  AppPreferences _normalizeCalendarFilters(
    AppPreferences preferences,
    TaskStoreState store,
    OrganizerStoreState organizer,
  ) {
    final validCategories = {
      for (final category in store.categories) category.id,
    };
    final activeProjects = {for (final project in store.projects) project.id};
    final projectId =
        preferences.calendarProjectId == '全部' ||
            activeProjects.contains(preferences.calendarProjectId)
        ? preferences.calendarProjectId
        : '全部';
    final droppedProject = projectId != preferences.calendarProjectId;
    var tagId = preferences.calendarTagId;
    if (tagId != '全部') {
      final tag = organizer.tags
          .where((tag) => !tag.deleted && tag.id == tagId)
          .firstOrNull;
      if (tag == null ||
          droppedProject ||
          (projectId != '全部' && tag.projectId != projectId)) {
        tagId = '全部';
      }
    }
    final categories =
        preferences.calendarCategoryIds
            .where(validCategories.contains)
            .toList(growable: false)
          ..sort();
    final priority =
        preferences.calendarPriority == '全部' ||
            TaskPriority.values.any(
              (item) => item.wireValue == preferences.calendarPriority,
            )
        ? preferences.calendarPriority
        : '全部';
    return preferences.copyWith(
      calendarCategoryIds: categories,
      calendarProjectId: projectId,
      calendarTagId: tagId,
      calendarPriority: priority,
    );
  }

  bool _sameCalendarFilter(AppPreferences left, AppPreferences right) {
    if (left.calendarCategoryIds.length != right.calendarCategoryIds.length) {
      return false;
    }
    for (var index = 0; index < left.calendarCategoryIds.length; index++) {
      if (left.calendarCategoryIds[index] != right.calendarCategoryIds[index]) {
        return false;
      }
    }
    return left.calendarProjectId == right.calendarProjectId &&
        left.calendarTagId == right.calendarTagId &&
        left.calendarPriority == right.calendarPriority;
  }

  Future<void> _showCalendarFilterSheet(BuildContext context) async {
    final store = ref.read(taskControllerProvider);
    final organizer = ref.read(organizerControllerProvider);
    final preferences =
        _desktopPreferences ?? ref.read<AppPreferences>(appPreferencesProvider);
    var selectedCategories = preferences.calendarCategoryIds.toSet();
    var selectedProject = preferences.calendarProjectId;
    var selectedTag = preferences.calendarTagId;
    var selectedPriority = preferences.calendarPriority;
    final categories = store.categories;
    final projects = store.projects;
    final allTags = organizer.tags
        .where((tag) => !tag.deleted)
        .toList(growable: false);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      enableDrag: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final projectTags = allTags
              .where(
                (tag) =>
                    selectedProject == '全部' || tag.projectId == selectedProject,
              )
              .toList(growable: false);
          final tagLabels = qhTagOptionLabels(projectTags, projects);
          if (selectedTag != '全部' &&
              !projectTags.any((tag) => tag.id == selectedTag)) {
            selectedTag = '全部';
          }
          final palette = QhPalette.of(context);
          final filterOrder = QhAppearanceScope.orderOf(context, 'filter');
          final actionsAtTop =
              QhAppearanceScope.layoutOf(
                context,
                'actions',
                page: 'calendar',
              ) ==
              'top';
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
                      key: const ValueKey('calendar-filter-clear'),
                      onPressed: () => setSheetState(() {
                        selectedCategories = <String>{};
                        selectedProject = '全部';
                        selectedTag = '全部';
                        selectedPriority = '全部';
                      }),
                      child: const Text('清除筛选'),
                    ),
                    const Spacer(),
                    FilledButton(
                      key: const ValueKey('calendar-filter-apply'),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      child: const Text('应用'),
                    ),
                  ],
                ),
              ),
            ],
          );
          return QhAppearancePage(
            page: 'calendar',
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: ConstrainedBox(
                key: const ValueKey('calendar-filter-sheet-root'),
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.84,
                ),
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
                                onPressed: () =>
                                    Navigator.of(sheetContext).pop(),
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
                                key: const ValueKey('calendar-filter-all'),
                                label: const Text('全部来源'),
                                selected: selectedCategories.isEmpty,
                                onSelected: (_) => setSheetState(
                                  () => selectedCategories = <String>{},
                                ),
                              ),
                              for (final category in categories)
                                ChoiceChip(
                                  key: ValueKey(
                                    'calendar-filter-category-${category.id}',
                                  ),
                                  avatar: Text(category.icon),
                                  label: Text(category.name),
                                  selected: selectedCategories.contains(
                                    category.id,
                                  ),
                                  onSelected: (_) {
                                    final next = {...selectedCategories};
                                    if (next.contains(category.id)) {
                                      next.remove(category.id);
                                    } else {
                                      next.add(category.id);
                                    }
                                    if (categories.isNotEmpty &&
                                        next.containsAll(
                                          categories.map((item) => item.id),
                                        )) {
                                      next.clear();
                                    }
                                    setSheetState(
                                      () => selectedCategories = next,
                                    );
                                  },
                                ),
                            ],
                          ),
                          for (final slot in filterOrder) ...[
                            const SizedBox(height: QhSpacing.md),
                            switch (slot) {
                              'project' => QhFilterSection(
                                title: '清单',
                                children: [
                                  ChoiceChip(
                                    key: const ValueKey(
                                      'calendar-filter-project-all',
                                    ),
                                    label: const Text('全部清单'),
                                    selected: selectedProject == '全部',
                                    onSelected: (_) => setSheetState(() {
                                      selectedProject = '全部';
                                      selectedTag = '全部';
                                    }),
                                  ),
                                  for (final project in projects)
                                    ChoiceChip(
                                      key: ValueKey(
                                        'calendar-filter-project-${project.id}',
                                      ),
                                      label: Text(project.name),
                                      selected: selectedProject == project.id,
                                      onSelected: (_) => setSheetState(() {
                                        selectedProject = project.id;
                                        if (selectedTag != '全部' &&
                                            !allTags.any(
                                              (tag) =>
                                                  tag.id == selectedTag &&
                                                  tag.projectId == project.id,
                                            )) {
                                          selectedTag = '全部';
                                        }
                                      }),
                                    ),
                                ],
                              ),
                              'tag' when projectTags.isNotEmpty =>
                                QhFilterSection(
                                  title: '标签',
                                  children: [
                                    ChoiceChip(
                                      key: const ValueKey(
                                        'calendar-filter-tag-all',
                                      ),
                                      label: const Text('全部标签'),
                                      selected: selectedTag == '全部',
                                      onSelected: (_) => setSheetState(
                                        () => selectedTag = '全部',
                                      ),
                                    ),
                                    for (final tag in projectTags)
                                      ChoiceChip(
                                        key: ValueKey(
                                          'calendar-filter-tag-${tag.id}',
                                        ),
                                        label: Text(tagLabels[tag.id]!),
                                        selected: selectedTag == tag.id,
                                        onSelected: (_) => setSheetState(
                                          () => selectedTag = tag.id,
                                        ),
                                      ),
                                  ],
                                ),
                              'priority' => QhFilterSection(
                                title: '优先级',
                                children: [
                                  ChoiceChip(
                                    key: const ValueKey(
                                      'calendar-filter-priority-all',
                                    ),
                                    label: const Text('全部优先级'),
                                    selected: selectedPriority == '全部',
                                    onSelected: (_) => setSheetState(
                                      () => selectedPriority = '全部',
                                    ),
                                  ),
                                  for (final priority in TaskPriority.values)
                                    ChoiceChip(
                                      key: ValueKey(
                                        'calendar-filter-priority-${priority.wireValue}',
                                      ),
                                      avatar: priorityFlag(context, priority),
                                      showCheckmark: false,
                                      label: Text(priority.label),
                                      selected:
                                          selectedPriority ==
                                          priority.wireValue,
                                      onSelected: (_) => setSheetState(
                                        () => selectedPriority =
                                            priority.wireValue,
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
          );
        },
      ),
    );
    if (result != true || !mounted) return;
    if (_desktopPreferences != null) {
      _updateState(
        () => _desktopPreferences = preferences.copyWith(
          calendarCategoryIds: selectedCategories.toList(),
          calendarProjectId: selectedProject,
          calendarTagId: selectedTag,
          calendarPriority: selectedPriority,
        ),
      );
      return;
    }
    ref
        .read(appPreferencesProvider.notifier)
        .setCalendarFilter(
          categoryIds: selectedCategories,
          projectId: selectedProject,
          tagId: selectedTag,
          priority: selectedPriority,
        );
  }
}
