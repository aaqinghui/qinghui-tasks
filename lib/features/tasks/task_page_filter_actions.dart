// Task sort and filter dialogs with their saved preference paths.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageFilterActions on _TaskPageState {
  Future<void> _showSortDialog(
    BuildContext context, {
    required bool manualAllowed,
    required _TaskSort selected,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('排序方式'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final sort in _TaskSort.values)
              if (manualAllowed || sort != _TaskSort.manual)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    final previous = _sort;
                    Navigator.of(dialogContext).pop();
                    if (previous == sort) return;
                    final preferences = ref.read(sharedPreferencesProvider);
                    _updateState(() => _sort = sort);
                    preferences.setString('tasks.sort_mode', sort.name);
                    ref.invalidate(desktopProjectionProvider);
                    ref.read(desktopControllerProvider.notifier).schedule();
                    final messenger = ScaffoldMessenger.of(context);
                    showQhMessage(
                      messenger,
                      '已切换为${_sortLabel(sort)}',
                      actionLabel: '撤销',
                      onAction: () {
                        preferences.setString('tasks.sort_mode', previous.name);
                        if (mounted) {
                          _updateState(() => _sort = previous);
                          ref.invalidate(desktopProjectionProvider);
                          ref
                              .read(desktopControllerProvider.notifier)
                              .schedule();
                        }
                        showQhMessage(messenger, '已撤销本次操作');
                      },
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _sortLabel(sort),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (sort == selected)
                          Icon(
                            Symbols.check_rounded,
                            size: 18,
                            color: QhPalette.of(context).primary,
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFilterSheet(
    BuildContext context, {
    required TaskLocation location,
    required SavedTaskFilter? activeFilter,
    required TaskStoreState store,
    required OrganizerStoreState organizer,
  }) async {
    final inboxOnly = location.view == TaskView.inbox;
    final initial =
        activeFilter?.criteria ??
        (inboxOnly
            ? _criteria(_inboxCriteria, projectId: 'inbox')
            : _effectiveCriteria(location));
    final result = await showModalBottomSheet<TaskFilterCriteria>(
      sheetAnimationStyle: qhSheetMotion(context),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => _TaskFilterSheet(
        title: activeFilter != null
            ? '编辑筛选器'
            : inboxOnly
            ? '筛选任务'
            : '筛选任务',
        initial: initial,
        inboxOnly: inboxOnly,
        fixedProjectId: location.view == TaskView.project
            ? location.projectId
            : null,
        fixedCategoryId: location.view == TaskView.category
            ? location.categoryId
            : null,
        allowProject:
            location.view == TaskView.all ||
            location.view == TaskView.category ||
            location.view == TaskView.filter,
        store: store,
        organizer: organizer,
      ),
    );
    if (result == null || !mounted) return;
    if (activeFilter != null) {
      ref
          .read(organizerControllerProvider.notifier)
          .saveFilter(
            id: activeFilter.id,
            name: activeFilter.name,
            criteria: result,
          );
      return;
    }
    _updateState(() {
      if (location.view == TaskView.inbox) {
        _inboxCriteria = result;
      } else {
        _listCriteria = result;
      }
    });
    _persistCriteria();
  }

  String _sortLabel(_TaskSort sort) {
    return switch (sort) {
      _TaskSort.date => '日期',
      _TaskSort.priority => '优先级',
      _TaskSort.created => '创建时间',
      _TaskSort.title => '标题',
      _TaskSort.manual => '手动排序',
    };
  }
}
