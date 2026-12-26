// Task search navigation and return-to-origin transitions.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageNavigation on _TaskPageState {
  void _openTask(Task task) {
    showTaskEntry(context, task);
  }

  void _openProjectSearchResult(TaskProject project) {
    if (widget.drawerSearch) {
      _pushSearchGroup(
        project.name,
        TaskFilterCriteria(projectId: project.id, includeCompleted: true),
      );
      return;
    }
    final origin = TaskSearchOrigin(
      location: ref.read(taskLocationProvider),
      inboxCriteria: _inboxCriteria,
      listCriteria: _listCriteria,
      query: _query,
      allLists: _searchAllLists,
      board: ref.read(taskBoardModeProvider),
    );
    _closeSearch();
    _updateState(() {
      _inboxCriteria = const TaskFilterCriteria();
      _listCriteria = const TaskFilterCriteria();
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          project.id == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(project.id),
        );
    ref.read(taskSearchOriginProvider.notifier).setOrigin(origin);
  }

  void _openTagSearchResult(TaskTag tag) {
    if (widget.drawerSearch) {
      _pushSearchGroup(
        '#${tag.name}',
        TaskFilterCriteria(
          projectId: tag.projectId,
          tagId: tag.id,
          includeCompleted: true,
        ),
      );
      return;
    }
    final origin = TaskSearchOrigin(
      location: ref.read(taskLocationProvider),
      inboxCriteria: _inboxCriteria,
      listCriteria: _listCriteria,
      query: _query,
      allLists: _searchAllLists,
      board: ref.read(taskBoardModeProvider),
    );
    final inboxProject = tag.projectId == 'inbox';
    _closeSearch();
    _updateState(() {
      if (inboxProject) {
        _inboxCriteria = TaskFilterCriteria(projectId: 'inbox', tagId: tag.id);
        _listCriteria = const TaskFilterCriteria();
      } else {
        _inboxCriteria = const TaskFilterCriteria();
        _listCriteria = TaskFilterCriteria(
          projectId: tag.projectId,
          tagId: tag.id,
        );
      }
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          inboxProject
              ? const TaskLocation.inbox()
              : TaskLocation.project(tag.projectId),
        );
    ref.read(taskSearchOriginProvider.notifier).setOrigin(origin);
  }

  void _restoreSearchOrigin() {
    if (!mounted) return;
    final origin = ref.read(taskSearchOriginProvider);
    if (origin == null) return;
    ref.read(taskSearchOriginProvider.notifier).clear();
    ref.read(taskLocationProvider.notifier).select(origin.location);
    _searchController.text = origin.query;
    _searchController.selection = TextSelection.collapsed(
      offset: origin.query.length,
    );
    _updateState(() {
      _inboxCriteria = origin.inboxCriteria;
      _listCriteria = origin.listCriteria;
      _query = origin.query;
      _searchAllLists = origin.allLists;
      _searchOpen = true;
    });
    _persistCriteria();
    ref.read(taskBoardModeProvider.notifier).select(origin.board);
    ref.read(searchOverlayActiveProvider.notifier).setActive(true);
  }

  void _applyTagSearchRequest(TaskTagFilterRequest request) {
    ref.read(taskTagFilterRequestProvider.notifier).clear();
    if (_searchOpen) _closeSearch();
    final inboxProject = request.projectId == 'inbox';
    _updateState(() {
      if (inboxProject) {
        _inboxCriteria = TaskFilterCriteria(
          projectId: 'inbox',
          tagId: request.tagId,
        );
        _listCriteria = const TaskFilterCriteria();
      } else {
        _inboxCriteria = const TaskFilterCriteria();
        _listCriteria = TaskFilterCriteria(
          projectId: request.projectId,
          tagId: request.tagId,
        );
      }
    });
    _persistCriteria();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          inboxProject
              ? const TaskLocation.inbox()
              : TaskLocation.project(request.projectId),
        );
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }
}
