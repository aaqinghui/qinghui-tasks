// Builds task sections from current, overdue, completed and search projections.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageSections on _TaskPageState {
  Widget _buildBody({
    required BuildContext context,
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required TaskLocation location,
    required DateTime today,
    required List<Task> open,
    required List<Task> currentOpen,
    required List<Task> overdue,
    required List<Task> completed,
    required String query,
    required bool showCompleted,
    required bool completedExpanded,
    required bool filterActive,
    required String? filterTitle,
    required bool manualAllowed,
    required bool selecting,
    required Set<String> selectedKeys,
    required ValueChanged<Task> onToggleSelection,
    required List<TaskProject> projectResults,
    required List<TaskTag> tagResults,
    required ValueChanged<TaskProject> onOpenProjectResult,
    required ValueChanged<TaskTag> onOpenTagResult,
    required Map<String, String> tagNames,
    required ValueChanged<List<String>> onReorder,
    required void Function(Task task, Task target, bool before) onMoveRelative,
  }) {
    final palette = QhPalette.of(context);
    final completedVisible = showCompleted && completed.isNotEmpty;
    final showHabits =
        !_searchOpen &&
        !selecting &&
        location.view == TaskView.today &&
        !filterActive;
    final habits = showHabits ? habitSectionRows(ref, today) : null;
    final isToday = location.view == TaskView.today;
    final displayEvents =
        !_searchOpen &&
        !selecting &&
        !filterActive &&
        (isToday || location.view == TaskView.upcoming);
    final window = (
      start: today,
      end: isToday ? today : TaskFilterProjector.upcomingEnd(today),
      tasks: true,
    );
    final projection = displayEvents
        ? ref.watch(calendarWindowProvider(window))
        : null;
    final events = projection?.events ?? const <ExternalEvent>[];
    final errors = projection?.errors ?? const <String>[];
    if ((habits == null || habits.isEmpty) &&
        events.isEmpty &&
        errors.isEmpty &&
        open.isEmpty &&
        !completedVisible &&
        projectResults.isEmpty &&
        tagResults.isEmpty) {
      final completedHidden =
          completed.isNotEmpty &&
          ref.read(appPreferencesProvider).completedMode ==
              CompletedDisplayMode.hide;
      final (title, message, icon) = _searchOpen
          ? ('没有匹配结果', '', Symbols.search_off_rounded)
          : completedHidden
          ? ('待办都完成了', '可在已完成任务中查看', Symbols.task_alt_rounded)
          : filterActive
          ? ('这里暂时没有待办', '点「＋」记一件事，或换个筛选条件看看。', Symbols.tune_rounded)
          : switch (location.view) {
              TaskView.today => ('今天没有安排', '', Symbols.today_rounded),
              TaskView.upcoming => ('未来没有待办', '', Symbols.event_note_rounded),
              TaskView.inbox => ('收集箱是空的', '', Symbols.inbox_rounded),
              TaskView.project => ('这份清单还没有任务', '', Symbols.tune_rounded),
              TaskView.category => ('这个分类还没有任务', '', Symbols.tune_rounded),
              _ => ('这里还没有任务', '', Symbols.tune_rounded),
            };
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: constraints.maxHeight,
            child: QhEmptyState(icon: icon, title: title, message: message),
          ),
        ),
      );
    }
    final slots = <String, List<Widget>>{};
    void addGroup({
      String slot = 'group1',
      required String title,
      required List<Task> tasks,
      required Color dotColor,
      String? groupDate,
      String? actionLabel,
      VoidCallback? onAction,
      String? emptyText,
      VoidCallback? onToggleCompleted,
      bool? completedExpanded,
      int? count,
      bool reorderable = false,
      bool headerInCard = true,
      bool completionGroup = false,
      bool keepEmpty = false,
    }) {
      // When the last visible row leaves, the section chrome or empty state
      // changes height too. Use the last transfer's clock for those pixels.
      Animation<double>? leaving;
      if (completedExpanded != false &&
          tasks.isNotEmpty &&
          _transfers.isNotEmpty) {
        for (final task in tasks) {
          final move = _transfers[_taskKey(task)];
          if (move == null ||
              !move.moving ||
              move.toCompleted == completionGroup) {
            leaving = null;
            break;
          }
          if (leaving == null || move.progress.value < leaving.value) {
            leaving = move.progress;
          }
        }
      }
      final section = Padding(
        padding: const EdgeInsets.only(bottom: QhSpacing.xs),
        child: TaskGroupSection(
          transfers: _transfers,
          recent: _recent,
          completedHeader: completionGroup ? _completedHeader : null,
          incomingEmpty: keepEmpty ? leaving : null,
          title: title,
          dotColor: dotColor,
          tasks: tasks,
          emptyText: emptyText,
          actionLabel: actionLabel,
          onAction: onAction,
          expanded: completedExpanded,
          onToggleExpanded: onToggleCompleted,
          count: count,
          headerInCard: headerInCard,
          store: store,
          organizer: organizer,
          today: today,
          groupDate: groupDate,
          tagNames: tagNames,
          onOpen: _openTask,
          onToggle: _toggleTask,
          completingKeys: _completionHolds.keys.toSet(),
          onLongPress: _showTaskActions,
          onSkipTask: _skipOccurrenceFromRow,
          selecting: selecting,
          selectedKeys: selectedKeys,
          onToggleSelection: onToggleSelection,
          onReorder: reorderable ? onReorder : null,
          onMoveRelative: reorderable ? onMoveRelative : null,
        ),
      );
      (slots[slot] ??= []).add(
        leaving == null || keepEmpty
            ? section
            : SizeTransition(
                sizeFactor: ReverseAnimation(leaving),
                child: section,
              ),
      );
    }

    final sceneOrder = _searchOpen && _searchAllLists
        ? QhAppearanceScope.orderOf(context, 'search')
        : switch (location.view) {
            TaskView.today => QhAppearanceScope.orderOf(context, 'today'),
            TaskView.inbox => QhAppearanceScope.orderOf(context, 'inbox'),
            TaskView.upcoming => QhAppearanceScope.orderOf(context, 'upcoming'),
            _ => QhAppearanceScope.orderOf(context, 'work'),
          };
    final activeSearchSlot = _searchOpen && !_searchAllLists
        ? sceneOrder.firstWhere(
            (slot) =>
                slot != 'done' &&
                (location.view != TaskView.today || slot != 'group2'),
            orElse: () => 'group1',
          )
        : 'group1';
    if (_searchOpen) {
      if (open.isNotEmpty) {
        addGroup(
          slot: activeSearchSlot,
          title: '任务',
          tasks: open,
          dotColor: palette.primary,
          reorderable: false,
        );
      }
      if (projectResults.isNotEmpty) {
        (slots['group1'] ??= []).add(
          _SearchOrganizationGroup(
            title: '清单',
            children: [
              for (final project in projectResults)
                _SearchOrganizationRow(
                  title: store.project(project.id).name,
                  subtitle: project.archived ? '已归档' : '',
                  icon: Symbols.folder_open_rounded,
                  onTap: () => onOpenProjectResult(project),
                ),
            ],
          ),
        );
      }
      if (tagResults.isNotEmpty) {
        (slots['group2'] ??= []).add(
          _SearchOrganizationGroup(
            title: '标签',
            children: [
              for (final tag in tagResults)
                _SearchOrganizationRow(
                  title: '#${tag.name}',
                  subtitle: store.project(tag.projectId).name,
                  icon: Symbols.label_rounded,
                  onTap: () => onOpenTagResult(tag),
                ),
            ],
          ),
        );
      }
    } else {
      switch (location.view) {
        case TaskView.today:
          if (overdue.isNotEmpty) {
            final reschedulable = overdue
                .where((task) => !_completionHolds.containsKey(_taskKey(task)))
                .toList();
            final canReschedule = !selecting && reschedulable.isNotEmpty;
            addGroup(
              slot: 'overdue',
              title: '已过期',
              tasks: overdue,
              dotColor: palette.highRed,
              actionLabel: canReschedule ? '顺延' : null,
              onAction: canReschedule
                  ? () => _moveOverdueToToday(reschedulable, today)
                  : null,
            );
          }
          if (currentOpen.isNotEmpty ||
              overdue.isNotEmpty ||
              completedVisible) {
            addGroup(
              title: '今天',
              tasks: currentOpen,
              dotColor: palette.primary,
              groupDate: isoDate(today),
              keepEmpty: true,
              emptyText: '这一天没有安排',
            );
          }
        case TaskView.upcoming:
          final tomorrow = addCalendarDays(today, 1);
          final todayRows = <Task>[];
          final tomorrowRows = <Task>[];
          final weekend = <Task>[];
          final other = <Task>[];
          for (final task in open) {
            final start = task.dueDate ?? task.endDate;
            final day = start == null ? null : dateOnly(start);
            if (day == today) {
              todayRows.add(task);
            } else if (day == tomorrow) {
              tomorrowRows.add(task);
            } else if (day != null && day.weekday >= DateTime.saturday) {
              weekend.add(task);
            } else {
              other.add(task);
            }
          }
          if (todayRows.isNotEmpty) {
            addGroup(
              slot: 'today',
              title: '今天',
              tasks: todayRows,
              dotColor: palette.primary,
              groupDate: isoDate(today),
            );
          }
          if (tomorrowRows.isNotEmpty) {
            addGroup(
              slot: 'tomorrow',
              title: calendarAgendaDateLabel(tomorrow, today),
              tasks: tomorrowRows,
              dotColor: palette.primary,
            );
          }
          if (weekend.isNotEmpty) {
            addGroup(
              slot: 'weekend',
              title: '周末',
              tasks: weekend,
              dotColor: palette.primary,
            );
          }
          if (other.isNotEmpty) {
            addGroup(
              slot: 'other',
              title: '未来 7 天',
              tasks: other,
              dotColor: palette.primary,
            );
          }
        case TaskView.inbox:
          if (open.isNotEmpty) {
            addGroup(
              slot: 'open',
              title: '收集箱',
              tasks: open,
              dotColor: palette.primary,
              reorderable: manualAllowed,
            );
          }
        case TaskView.all:
        case TaskView.project:
        case TaskView.category:
        case TaskView.filter:
          if (manualAllowed) {
            final sceneOrder = QhAppearanceScope.orderOf(context, 'work');
            final manualSlot = sceneOrder.firstWhere(
              (slot) => slot != 'done',
              orElse: () => 'group1',
            );
            addGroup(
              slot: manualSlot,
              keepEmpty: true,
              title: _workspaceSectionTitle(
                location,
                store,
                activeFilterName: filterTitle,
              ),
              tasks: open,
              dotColor: palette.primary,
              reorderable: true,
            );
          } else {
            final todayRows = open
                .where(
                  (task) =>
                      task.dueDate != null && dateOnly(task.dueDate!) == today,
                )
                .toList(growable: false);
            final todayKeys = todayRows.map(_taskKey).toSet();
            final later = open
                .where((task) => !todayKeys.contains(_taskKey(task)))
                .toList(growable: false);
            if (todayRows.isNotEmpty) {
              addGroup(
                slot: 'group1',
                title: '今天',
                tasks: todayRows,
                dotColor: palette.primary,
              );
            }
            if (later.isNotEmpty) {
              addGroup(
                slot: 'group2',
                title: '稍后',
                tasks: later,
                dotColor: palette.primary,
              );
            }
          }
      }
    }
    if (completedVisible) {
      final collapsible =
          !(_searchOpen && _searchCriteria.includeCompleted) &&
          ref.read(appPreferencesProvider).completedMode ==
              CompletedDisplayMode.collapse;
      final completedSlot = _searchOpen && _searchAllLists
          ? 'completed'
          : switch (location.view) {
              TaskView.today => 'group2',
              TaskView.inbox => 'done',
              _ => 'completed',
            };
      addGroup(
        slot: completedSlot,
        completionGroup: true,
        title: '已完成',
        // Keep the same projection during a fold. The reveal drops its
        // subtree when closed and never keeps a stale copy of task widgets.
        tasks: completed,
        count: completed.length,
        dotColor: palette.green,
        completedExpanded: collapsible ? completedExpanded : null,
        headerInCard: true,
        reorderable: manualAllowed,
        onToggleCompleted: collapsible
            ? () => _updateState(() => _completedExpanded = !_completedExpanded)
            : null,
      );
    }
    final children = <Widget>[
      if (errors.isNotEmpty)
        ListTile(
          title: Text(errors.first),
          trailing: TextButton(
            onPressed: () {
              ref.invalidate(deviceEventsProvider(window));
              ref.invalidate(fileCalendarsProvider);
            },
            child: const Text('重试'),
          ),
        ),
      if (events.isNotEmpty)
        QhSectionCard(
          margin: const EdgeInsets.only(bottom: QhSpacing.sm),
          children: [
            for (final event in events)
              ListTile(
                leading: const Icon(Symbols.event_rounded),
                title: Text(event.title.isEmpty ? '未命名日程' : event.title),
                subtitle: Text(
                  [
                    if (!isToday) isoDate(event.startDate),
                    if (event.allDay)
                      '全天'
                    else if (event.startTimeMinutes != null)
                      formatWallTime(event.startTimeMinutes!),
                    event.calendarName,
                  ].join(' · '),
                ),
                onTap: () => showExternalEventDetail(context, event),
              ),
          ],
        ),
    ];
    void emitSlot(String slot) {
      final values = slots.remove(slot);
      if (values != null) children.addAll(values);
    }

    if (query.isEmpty) emitSlot('overdue');
    if (location.view == TaskView.upcoming) emitSlot('today');
    for (final slot in sceneOrder) {
      emitSlot(slot);
      if (slot == 'group1' && habits != null && habits.isNotEmpty) {
        children.add(HabitSection(rows: habits, date: today));
      }
    }
    if (!sceneOrder.contains('group1') && habits != null && habits.isNotEmpty) {
      children.add(HabitSection(rows: habits, date: today));
    }
    if (query.isEmpty && location.view == TaskView.upcoming) {
      emitSlot('other');
    }
    if (completedVisible) emitSlot('completed');
    for (final slot in slots.keys.toList()) {
      emitSlot(slot);
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (_locating != null &&
            event.depth == 0 &&
            ((event is ScrollStartNotification && event.dragDetails != null) ||
                (event is ScrollUpdateNotification &&
                    event.dragDetails != null) ||
                (event is UserScrollNotification &&
                    event.direction != ScrollDirection.idle))) {
          _cancelLocate(restore: false);
        }
        return false;
      },
      // Pointer down can put the scroll into Hold and resolve animateTo a
      // frame before a drag wins. Relinquish the seek without jumping back.
      child: Listener(
        onPointerDown: (_) => _cancelLocate(restore: false),
        child: ListView(
          controller: _taskScroll,
          key: _searchOpen
              ? PageStorageKey((
                  'task-search',
                  location,
                  query,
                  _searchAllLists,
                  jsonEncode(_searchCriteria.toJson()),
                ))
              : PageStorageKey(
                  'task-list-${location.view.name}-${location.projectId ?? ''}-${location.categoryId ?? ''}-${location.filterId ?? ''}',
                ),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: QhSpacing.xs, bottom: 112),
          children: children,
        ),
      ),
    );
  }

  String _workspaceSectionTitle(
    TaskLocation location,
    TaskStoreState store, {
    String? activeFilterName,
  }) {
    return switch (location.view) {
      TaskView.inbox => '收集箱',
      TaskView.project => store.project(location.projectId ?? 'inbox').name,
      TaskView.category => store.category(location.categoryId ?? 'life').name,
      TaskView.filter => activeFilterName ?? '筛选结果',
      _ => '所有任务',
    };
  }

  String _kanbanLabel(OrganizerStoreState organizer, Task task) {
    return kanbanStatusLabel(
      task.kanbanColumnId,
      organizer.columnsFor(task.projectId),
    );
  }
}
