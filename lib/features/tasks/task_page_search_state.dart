// Task search visibility and query lifecycle.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageSearchState on _TaskPageState {
  void _openSearch() {
    if (!mounted) return;
    ref.read(searchOverlayActiveProvider.notifier).setActive(true);
    _updateState(() => _searchOpen = true);
  }

  void _closeSearch() {
    if (widget.drawerSearch) {
      Navigator.of(context).pop();
      return;
    }
    _searchController.clear();
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    _updateState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
      _searchCriteria = const TaskFilterCriteria();
    });
  }

  // Keep drawer searches on their own routes. Opening a result must leave
  // the underlying tab, task location and saved filter preferences untouched.
  void _pushSearchGroup(String title, TaskFilterCriteria criteria) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: SafeArea(
            child: CompletionSurface(
              active: true,
              child: TaskPage(
                drawerSearch: true,
                result: (title: title, criteria: criteria),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Task> _filterSearch(
    List<Task> tasks,
    OrganizerStoreState organizer,
    Map<String, String> tagNames,
    DateTime today,
  ) {
    final criteria = _searchCriteria;
    final tag = organizer.tags
        .where((t) => !t.deleted && t.id == criteria.tagId)
        .firstOrNull;
    if (criteria.tagId != TaskFilterCriteria.all && tag == null) {
      return const [];
    }
    return _dedupeTasks(
      TaskFilterProjector.project(
        tasks,
        criteria,
        tagProjects: {if (tag != null) tag.id: tag.projectId},
        today: today,
        tagNames: tagNames,
      ),
    );
  }

  Future<void> _showSearchFilters(
    String title,
    TaskStoreState store,
    OrganizerStoreState organizer,
  ) async {
    FocusScope.of(context).unfocus();
    // The standalone drawer search always searches all lists. Only the
    // in-page search can be limited to the page it was opened from.
    final scopeToggle = !widget.drawerSearch;
    var scoped = scopeToggle && !_searchAllLists;
    final criteria = await showModalBottomSheet<TaskFilterCriteria>(
      sheetAnimationStyle: qhSheetMotion(context),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (_) => _TaskFilterSheet(
        title: '筛选搜索结果',
        initial: _sanitizeCriteria(_searchCriteria, store, organizer),
        inboxOnly: false,
        fixedProjectId: null,
        fixedCategoryId: null,
        allowProject: true,
        store: store,
        organizer: organizer,
        searchView: scopeToggle ? title : null,
        limitToView: scoped,
        onSearchScope: scopeToggle ? (value) => scoped = value : null,
        collapsible: true,
      ),
    );
    if (!mounted || criteria == null || !_searchOpen) return;
    _updateState(() {
      if (scopeToggle) _searchAllLists = !scoped;
      _searchCriteria = criteria;
    });
  }

  Widget _searchHeader(
    BuildContext context,
    String title,
    TaskStoreState store,
    OrganizerStoreState organizer,
    _TaskSort sort,
  ) {
    final result = widget.result;
    Widget sortButton() => IconButton(
      tooltip: '排序方式',
      onPressed: () =>
          _showSortDialog(context, manualAllowed: false, selected: sort),
      icon: const Icon(Symbols.sort_rounded),
    );
    if (result != null) {
      return QhPageHeader(
        title: result.title,
        leading: BackButton(onPressed: _closeSearch),
        actions: [sortButton()],
      );
    }
    final palette = QhPalette.of(context);
    final filter = _searchCriteria;
    final chips = <Widget>[];
    void chip(String label, VoidCallback remove) {
      chips.add(
        InputChip(
          key: ValueKey(('search-chip', chips.length, label)),
          label: Text(label, overflow: TextOverflow.ellipsis),
          deleteButtonTooltipMessage: '移除$label',
          onDeleted: () => _updateState(remove),
        ),
      );
    }

    if (!_searchAllLists) chip(title, () => _searchAllLists = true);
    if (filter.projectId != TaskFilterCriteria.all) {
      chip(
        store.project(filter.projectId).name,
        () => _searchCriteria = _criteria(
          filter,
          projectId: TaskFilterCriteria.all,
        ),
      );
    }
    if (filter.dateScope != TaskFilterDateScope.all) {
      chip(
        filter.dateScope.label,
        () => _searchCriteria = _criteria(
          filter,
          dateScope: TaskFilterDateScope.all,
        ),
      );
    }
    if (filter.priority != TaskFilterCriteria.all) {
      chip(
        '${TaskPriority.fromWire(filter.priority).label}优先级',
        () => _searchCriteria = _criteria(
          filter,
          priority: TaskFilterCriteria.all,
        ),
      );
    }
    if (filter.categoryId != TaskFilterCriteria.all) {
      chip(
        store.category(filter.categoryId).name,
        () => _searchCriteria = _criteria(
          filter,
          categoryId: TaskFilterCriteria.all,
        ),
      );
    }
    if (filter.tagId != TaskFilterCriteria.all) {
      final tag = organizer.tags
          .where((t) => t.id == filter.tagId && !t.deleted)
          .firstOrNull;
      chip(
        tag == null ? '失效标签' : '#${tag.name}',
        () =>
            _searchCriteria = _criteria(filter, tagId: TaskFilterCriteria.all),
      );
    }
    if (filter.includeCompleted) {
      chip(
        '显示已完成',
        () => _searchCriteria = _criteria(filter, includeCompleted: false),
      );
    }
    return Material(
      color: palette.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: QhSpacing.xs,
              horizontal: QhSpacing.xxs,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '关闭搜索',
                  onPressed: _closeSearch,
                  icon: const Icon(Symbols.arrow_back_rounded),
                ),
                Expanded(
                  child: TextField(
                    key: const ValueKey('task-search-input'),
                    controller: _searchController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    style: Theme.of(context).textTheme.bodyLarge,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: palette.canvas,
                      hintText: chips.isEmpty ? '搜索任务、清单或标签' : '搜索任务',
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清空搜索',
                              onPressed: () {
                                _searchController.clear();
                                _updateState(() => _query = '');
                              },
                              icon: const Icon(Symbols.close_rounded),
                            ),
                    ),
                    onChanged: (value) => _updateState(() => _query = value),
                  ),
                ),
                sortButton(),
                IconButton(
                  tooltip: '筛选搜索结果',
                  onPressed: () => _showSearchFilters(title, store, organizer),
                  icon: Badge(
                    isLabelVisible: chips.isNotEmpty,
                    backgroundColor: palette.primary,
                    child: const Icon(Symbols.filter_alt_rounded),
                  ),
                ),
              ],
            ),
          ),
          if (chips.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                0,
                QhSpacing.md,
                QhSpacing.xs,
              ),
              child: Row(spacing: QhSpacing.xs, children: chips),
            ),
        ],
      ),
    );
  }
}
