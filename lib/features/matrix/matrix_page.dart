// Matrix page with persisted filters and quadrant task cards.
// Filter identifiers are sanitized when lists, categories or tags disappear;
// task state and selection are shared with the task repository.
import '../../design/main_drawer.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/matrix_controller.dart';
import 'matrix_rules_page.dart';
import '../../application/organizer_controller.dart';
import '../../application/navigation_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/board.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/matrix.dart';
import '../tasks/task_editor_sheet.dart';

part 'matrix_filter_sheet.dart';
part 'matrix_motion.dart';
part 'matrix_task_sections.dart';

enum _Quadrant { importantUrgent, importantLater, urgentOnly, later }

class MatrixPage extends ConsumerStatefulWidget {
  const MatrixPage({super.key});

  @override
  ConsumerState<MatrixPage> createState() => _MatrixPageState();
}

class _MatrixPageState extends ConsumerState<MatrixPage>
    with SingleTickerProviderStateMixin {
  late final _motion = _MatrixMotion(this);
  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  Set<String> _categoryIds = {};
  String _projectId = '全部';
  String _tagId = '全部';
  String _priority = '全部';
  List<Task>? _cachedDisplayTasks;
  Object? _cachedTasks;
  Object? _cachedTags;
  Object? _cachedBoards;
  DateTime? _cachedToday;
  String? _cachedFilterKey;

  bool _visible(Task t) {
    final org = ref.read(organizerControllerProvider);
    return _matchesFilter(t, org.tags) && _matchesQuery(t, org);
  }

  MatrixScope? get _currentScope =>
      _filterActive || _query.trim().isNotEmpty ? _visible : null;
  Future<void> _rules() =>
      openMatrixRules(context, ref, visible: _currentScope);
  void _explain(Task task) =>
      showMatrixReason(context, ref, task, visible: _currentScope);

  @override
  void initState() {
    super.initState();
    final preferences = ref.read(sharedPreferencesProvider);
    _categoryIds =
        preferences.getStringList('matrix.filter_categories')?.toSet() ?? {};
    _projectId = preferences.getString('matrix.filter_project') ?? '全部';
    _tagId = preferences.getString('matrix.filter_tag') ?? '全部';
    _priority = preferences.getString('matrix.filter_priority') ?? '全部';
  }

  @override
  void dispose() {
    _motion.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool get _filterActive =>
      _categoryIds.isNotEmpty ||
      _projectId != '全部' ||
      _tagId != '全部' ||
      _priority != '全部';

  void _toggleSearch() {
    if (_searchOpen) {
      _closeSearch();
    } else {
      setState(() => _searchOpen = true);
      ref.read(searchOverlayActiveProvider.notifier).setActive(true);
    }
  }

  void _closeSearch() {
    if (!_searchOpen) return;
    _searchController.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
    });
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
  }

  bool _matchesFilter(Task task, List<TaskTag> tags) {
    if (_categoryIds.isNotEmpty && !_categoryIds.contains(task.categoryId)) {
      return false;
    }
    if (_projectId != '全部' && task.projectId != _projectId) return false;
    if (_priority != '全部' && task.priority.wireValue != _priority) {
      return false;
    }
    if (_tagId != '全部') {
      final selected = tags.where((tag) => tag.id == _tagId).firstOrNull;
      if (selected == null || selected.projectId != task.projectId) {
        return false;
      }
      final matches =
          task.labels.contains(_tagId) ||
          (task.labels.any(
            (label) => label.toLowerCase() == selected.name.toLowerCase(),
          ));
      if (!matches) return false;
    }
    return true;
  }

  bool _matchesQuery(Task task, OrganizerStoreState organizer) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    final tagQuery = query.startsWith('#') ? query.substring(1) : query;
    final kanban = kanbanStatusLabel(
      task.kanbanColumnId,
      organizer.columnsFor(task.projectId),
    ).toLowerCase();
    return task.title.toLowerCase().contains(query) ||
        taskNoteText(task.note).toLowerCase().contains(query) ||
        task.url.toLowerCase().contains(query) ||
        kanban.contains(query) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(query),
        ) ||
        task.labels.any((label) {
          final tag = organizer.tags
              .where((item) => item.id == label)
              .firstOrNull;
          final name = tag?.name ?? label;
          return name.toLowerCase().contains(tagQuery);
        });
  }

  Future<void> _openFilterSheet(
    BuildContext context, {
    required TaskStoreState store,
    required OrganizerStoreState organizer,
  }) async {
    final result = await showModalBottomSheet<_MatrixFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      enableDrag: false,
      builder: (_) => _MatrixFilterSheet(
        initial: _MatrixFilter(
          categoryIds: _categoryIds,
          projectId: _projectId,
          tagId: _tagId,
          priority: _priority,
        ),
        store: store,
        organizer: organizer,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _categoryIds = result.categoryIds;
      _projectId = result.projectId;
      _tagId = result.tagId;
      _priority = result.priority;
    });
    _persistFilter();
  }

  void _persistFilter() {
    final preferences = ref.read(sharedPreferencesProvider);
    if (_categoryIds.isEmpty) {
      preferences.remove('matrix.filter_categories');
    } else {
      preferences.setStringList(
        'matrix.filter_categories',
        _categoryIds.toList(growable: false)..sort(),
      );
    }
    if (_projectId == '全部') {
      preferences.remove('matrix.filter_project');
    } else {
      preferences.setString('matrix.filter_project', _projectId);
    }
    if (_tagId == '全部') {
      preferences.remove('matrix.filter_tag');
    } else {
      preferences.setString('matrix.filter_tag', _tagId);
    }
    if (_priority == '全部') {
      preferences.remove('matrix.filter_priority');
    } else {
      preferences.setString('matrix.filter_priority', _priority);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(searchCloseRequestProvider, (_, _) {
      if (_searchOpen) _closeSearch();
    });
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final validCategories = {
      for (final category in store.categories) category.id,
    };
    final validProjects = {for (final project in store.projects) project.id};
    final nextCategories = _categoryIds.intersection(validCategories);
    final nextProject = _projectId == '全部' || validProjects.contains(_projectId)
        ? _projectId
        : '全部';
    final droppedProject = nextProject != _projectId;
    var nextTag = _tagId;
    if (nextTag != '全部') {
      final tag = organizer.tags
          .where((tag) => !tag.deleted && tag.id == nextTag)
          .firstOrNull;
      if (tag == null ||
          droppedProject ||
          (nextProject != '全部' && tag.projectId != nextProject)) {
        nextTag = '全部';
      }
    }
    final nextPriority =
        _priority == '全部' ||
            TaskPriority.values.any((item) => item.wireValue == _priority)
        ? _priority
        : '全部';
    if (nextCategories.length != _categoryIds.length ||
        nextProject != _projectId ||
        nextTag != _tagId ||
        nextPriority != _priority) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _categoryIds = nextCategories;
          _projectId = nextProject;
          _tagId = nextTag;
          _priority = nextPriority;
        });
        _persistFilter();
      });
    }
    final today = ref.watch(matrixTodayProvider);
    final snapshot = ref.watch(matrixStateProvider);
    final profile = snapshot.rules.active;
    final evaluator = MatrixEvaluator(
      profile,
      ref.watch(matrixCatalogProvider),
      today,
    );
    final query = _query.trim();
    final blankSearch = _searchOpen && _searchAllLists && query.isEmpty;
    final workspaceResults = _searchOpen && _searchAllLists && query.isNotEmpty;
    final filterKey = [
      _searchAllLists ? 'all' : 'scope',
      query,
      (_categoryIds.toList()..sort()).join(','),
      _projectId,
      _tagId,
      _priority,
    ].join('|');
    final List<Task> displayTasks;
    if (_cachedDisplayTasks != null &&
        identical(_cachedTasks, store.tasks) &&
        identical(_cachedTags, organizer.tags) &&
        identical(_cachedBoards, organizer.boardColumns) &&
        _cachedToday == today &&
        _cachedFilterKey == filterKey) {
      displayTasks = _cachedDisplayTasks!;
    } else {
      displayTasks = _searchAllLists && query.isNotEmpty
          ? store.tasks
                .map((task) => matrixDisplayTask(task, today))
                .whereType<Task>()
                .where((task) => _matchesQuery(task, organizer))
                .toList(growable: false)
          : store.tasks
                .map((task) => matrixDisplayTask(task, today))
                .whereType<Task>()
                .where((task) => _matchesFilter(task, organizer.tags))
                .where((task) => _matchesQuery(task, organizer))
                .toList(growable: false);
      _cachedDisplayTasks = displayTasks;
      _cachedTasks = store.tasks;
      _cachedTags = organizer.tags;
      _cachedBoards = organizer.boardColumns;
      _cachedToday = today;
      _cachedFilterKey = filterKey;
    }
    final normalizedQuery = query.toLowerCase();
    final projectResults = _searchAllLists && query.isNotEmpty
        ? [...store.projects, ...store.archivedProjects]
              .where(
                (project) => store
                    .project(project.id)
                    .name
                    .toLowerCase()
                    .contains(normalizedQuery),
              )
              .toList(growable: false)
        : const <TaskProject>[];
    final tagQuery = normalizedQuery.startsWith('#')
        ? normalizedQuery.substring(1)
        : normalizedQuery;
    final tagResults =
        _searchAllLists && query.isNotEmpty && tagQuery.isNotEmpty
        ? organizer.tags
              .where(
                (tag) =>
                    !tag.deleted && tag.name.toLowerCase().contains(tagQuery),
              )
              .toList(growable: false)
        : const <TaskTag>[];
    final buckets = <_Quadrant, List<Task>>{
      for (final quadrant in _Quadrant.values) quadrant: [],
    };
    for (final task in displayTasks) {
      final quadrant = switch (evaluator
          .decide(task, explain: false)
          .quadrant) {
        MatrixQuadrant.importantUrgent => _Quadrant.importantUrgent,
        MatrixQuadrant.importantNotUrgent => _Quadrant.importantLater,
        MatrixQuadrant.notImportantUrgent => _Quadrant.urgentOnly,
        MatrixQuadrant.notImportantNotUrgent => _Quadrant.later,
      };
      buckets[quadrant]!.add(task);
    }
    final taskRoots = {for (final task in store.tasks) task.id: task};
    for (final tasks in buckets.values) {
      tasks.sort(
        (left, right) => compareMatrixTasks(left, right, roots: taskRoots),
      );
    }
    final palette = QhPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.75;
    final compactActions =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(16) >= 28;
    final sectionsLayout =
        QhAppearanceScope.layoutOf(context, 'matrix', page: 'matrix') ==
        'sections';
    final sections = [
      _MatrixSection(
        motion: _motion,
        onExplain: _explain,
        quadrant: _Quadrant.importantUrgent,
        title: '重要且紧急',
        color: palette.highRed,
        background: palette.redSoft,
        tasks: buckets[_Quadrant.importantUrgent]!,
        today: today,
      ),
      _MatrixSection(
        motion: _motion,
        onExplain: _explain,
        quadrant: _Quadrant.importantLater,
        title: '重要不紧急',
        color: palette.primary,
        background: palette.primarySoft,
        tasks: buckets[_Quadrant.importantLater]!,
        today: today,
      ),
      _MatrixSection(
        motion: _motion,
        onExplain: _explain,
        quadrant: _Quadrant.urgentOnly,
        title: '不重要但紧急',
        color: palette.amber,
        background: palette.amberSoft,
        tasks: buckets[_Quadrant.urgentOnly]!,
        today: today,
      ),
      _MatrixSection(
        motion: _motion,
        onExplain: _explain,
        quadrant: _Quadrant.later,
        title: '不重要不紧急',
        color: palette.green,
        background: palette.greenSoft,
        tasks: buckets[_Quadrant.later]!,
        today: today,
      ),
    ];
    _motion.update(
      snapshot.revision,
      buckets,
      MediaQuery.disableAnimationsOf(context) ||
          workspaceResults ||
          blankSearch,
    );
    return _motion.wrap(
      Column(
        children: [
          Material(
            color: palette.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.xs,
                    QhSpacing.xxs,
                    QhSpacing.xs,
                    QhSpacing.xxs,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '打开清单导航',
                          onPressed: () => MainDrawerScope.show(context),
                          icon: const Icon(Symbols.menu_rounded),
                        ),
                        Expanded(
                          child: Text(
                            '矩阵',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: _searchOpen ? '关闭搜索' : '搜索任务',
                          onPressed: _toggleSearch,
                          icon: Icon(
                            _searchOpen
                                ? Symbols.close_rounded
                                : Symbols.search_rounded,
                          ),
                        ),
                        if (!_searchOpen)
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              IconButton(
                                key: const ValueKey('matrix-filter-button'),
                                tooltip: _filterActive ? '矩阵筛选，已启用' : '矩阵筛选',
                                onPressed: () => _openFilterSheet(
                                  context,
                                  store: store,
                                  organizer: organizer,
                                ),
                                style: _filterActive
                                    ? IconButton.styleFrom(
                                        backgroundColor: palette.primarySoft,
                                      )
                                    : null,
                                icon: Icon(
                                  Symbols.filter_alt_rounded,
                                  color: _filterActive
                                      ? palette.primary
                                      : palette.ink,
                                ),
                              ),
                              if (_filterActive)
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: palette.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        if (!_searchOpen && compactActions)
                          PopupMenuButton<String>(
                            tooltip: '更多矩阵操作',
                            icon: const Icon(Symbols.more_horiz_rounded),
                            onSelected: (_) => _rules(),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'rules',
                                child: Text('矩阵规则'),
                              ),
                            ],
                          )
                        else if (!_searchOpen)
                          IconButton(
                            key: const ValueKey('matrix-rules-button'),
                            tooltip: '矩阵规则，当前使用${profile['name']}',
                            icon: Icon(
                              snapshot.readOnly || evaluator.warnings.isNotEmpty
                                  ? Symbols.warning_rounded
                                  : Symbols.tune_rounded,
                            ),
                            onPressed: _rules,
                          ),
                      ],
                    ),
                  ),
                ),
                if (_searchOpen) ...[
                  QhSearchScopeLayout(
                    searchField: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        QhSpacing.md,
                        QhSpacing.xs,
                        QhSpacing.md,
                        QhSpacing.xs,
                      ),
                      child: TextField(
                        key: const ValueKey('matrix-search-input'),
                        controller: _searchController,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: _searchAllLists ? '任务、清单或标签' : '搜索当前范围',
                          prefixIcon: const Icon(Symbols.search_rounded),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空搜索',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Symbols.close_rounded),
                                ),
                        ),
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                    allLists: _searchAllLists,
                    onChanged: (value) =>
                        setState(() => _searchAllLists = value),
                  ),
                ],
                Divider(height: 1, thickness: 1, color: palette.line),
              ],
            ),
          ),
          Expanded(
            child: blankSearch
                ? ColoredBox(
                    color: palette.canvas,
                    child: const SizedBox.expand(),
                  )
                : workspaceResults
                ? _buildWorkspaceResults(
                    context,
                    store: store,
                    tasks: displayTasks,
                    projects: projectResults,
                    tags: tagResults,
                  )
                : displayTasks.isEmpty && query.isNotEmpty
                ? const QhEmptyState(
                    icon: Symbols.search_off_rounded,
                    title: '没有找到结果',
                    message: '换个关键词再试试',
                  )
                : largeText || sectionsLayout
                ? CustomScrollView(
                    slivers: [
                      for (final section in sections)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            QhSpacing.md,
                            QhSpacing.sm,
                            QhSpacing.md,
                            0,
                          ),
                          sliver: section.sliver(context),
                        ),
                      const SliverToBoxAdapter(
                        child: SizedBox(
                          height: QhControl.bottomBarHeight + QhSpacing.md,
                        ),
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.sm,
                      QhSpacing.md,
                      QhSpacing.sm,
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(child: sections[0].build(context)),
                              const SizedBox(width: 10),
                              Expanded(child: sections[1].build(context)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Expanded(child: sections[2].build(context)),
                              const SizedBox(width: 10),
                              Expanded(child: sections[3].build(context)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspaceResults(
    BuildContext context, {
    required TaskStoreState store,
    required List<Task> tasks,
    required List<TaskProject> projects,
    required List<TaskTag> tags,
  }) {
    final palette = QhPalette.of(context);
    if (tasks.isEmpty && projects.isEmpty && tags.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.search_off_rounded,
        title: '没有找到结果',
        message: '换个关键词再试试',
      );
    }
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.xs,
        QhSpacing.sm,
        QhSpacing.xs,
        QhSpacing.xs,
      ),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        112,
      ),
      children: [
        if (tasks.isNotEmpty) ...[
          heading('任务'),
          for (final task in tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: QhSpacing.xs),
              child: Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(QhRadii.md),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    store.project(task.projectId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => showTaskEntry(context, task),
                ),
              ),
            ),
        ],
        if (projects.isNotEmpty) ...[
          heading('清单'),
          for (final project in projects)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xs,
              ),
              leading: const Icon(Symbols.folder_open_rounded),
              title: Text(store.project(project.id).name),
              subtitle: project.archived ? const Text('已归档') : null,
              onTap: () => _openProjectResult(project),
            ),
        ],
        if (tags.isNotEmpty) ...[
          heading('标签'),
          for (final tag in tags)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xs,
              ),
              leading: const Icon(Symbols.label_rounded),
              title: Text('#${tag.name}'),
              subtitle: Text(store.project(tag.projectId).name),
              onTap: () => _openTagResult(tag),
            ),
        ],
      ],
    );
  }

  void _openProjectResult(TaskProject project) {
    _closeSearch();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          project.id == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(project.id),
        );
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }

  void _openTagResult(TaskTag tag) {
    _closeSearch();
    ref
        .read(taskTagFilterRequestProvider.notifier)
        .request(tag.projectId, tag.id);
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }
}
