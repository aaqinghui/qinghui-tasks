// Matrix page with persisted filters and quadrant task cards.
// Filter identifiers are sanitized when lists, categories or tags disappear;
// task state and selection are shared with the task repository.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/organizer_controller.dart';
import '../../application/navigation_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/matrix.dart';
import '../tasks/task_editor_sheet.dart';

enum _Quadrant { importantUrgent, importantLater, urgentOnly, later }

class MatrixPage extends ConsumerStatefulWidget {
  const MatrixPage({super.key});

  @override
  ConsumerState<MatrixPage> createState() => _MatrixPageState();
}

class _MatrixPageState extends ConsumerState<MatrixPage> {
  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  Set<String> _categoryIds = {};
  String _projectId = '全部';
  String _tagId = '全部';
  String _priority = '全部';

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
      final matches =
          task.labels.contains(_tagId) ||
          (selected != null &&
              task.labels.any(
                (label) => label.toLowerCase() == selected.name.toLowerCase(),
              ));
      if (!matches) return false;
    }
    return true;
  }

  bool _matchesQuery(Task task, List<TaskTag> tags) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    final tagQuery = query.startsWith('#') ? query.substring(1) : query;
    return task.title.toLowerCase().contains(query) ||
        task.note.toLowerCase().contains(query) ||
        task.url.toLowerCase().contains(query) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(query),
        ) ||
        task.labels.any((label) {
          final tag = tags.where((item) => item.id == label).firstOrNull;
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
      isDismissible: false,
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
    final validTags = {
      for (final tag in organizer.tags)
        if (!tag.deleted) tag.id,
    };
    final nextCategories = _categoryIds.intersection(validCategories);
    final nextProject = _projectId == '全部' || validProjects.contains(_projectId)
        ? _projectId
        : '全部';
    final nextTag = _tagId == '全部' || validTags.contains(_tagId)
        ? _tagId
        : '全部';
    if (nextCategories.length != _categoryIds.length ||
        nextProject != _projectId ||
        nextTag != _tagId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _categoryIds = nextCategories;
          _projectId = nextProject;
          _tagId = nextTag;
        });
        _persistFilter();
      });
    }
    final today = dateOnly(DateTime.now());
    final query = _query.trim();
    final blankSearch = _searchOpen && _searchAllLists && query.isEmpty;
    final workspaceResults = _searchOpen && _searchAllLists && query.isNotEmpty;
    final displayTasks = _searchAllLists && query.isNotEmpty
        ? store.tasks
              .map((task) => matrixDisplayTask(task, today))
              .whereType<Task>()
              .where((task) => _matchesQuery(task, organizer.tags))
              .toList(growable: false)
        : store.tasks
              .map((task) => matrixDisplayTask(task, today))
              .whereType<Task>()
              .where((task) => _matchesFilter(task, organizer.tags))
              .where((task) => _matchesQuery(task, organizer.tags))
              .toList(growable: false);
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
      final quadrant = switch (matrixQuadrant(task, today)) {
        MatrixQuadrant.importantUrgent => _Quadrant.importantUrgent,
        MatrixQuadrant.importantNotUrgent => _Quadrant.importantLater,
        MatrixQuadrant.notImportantUrgent => _Quadrant.urgentOnly,
        MatrixQuadrant.notImportantNotUrgent => _Quadrant.later,
      };
      buckets[quadrant]!.add(task);
    }
    for (final tasks in buckets.values) {
      tasks.sort((left, right) {
        final leftDate = left.dueDate ?? left.endDate ?? DateTime(9999);
        final rightDate = right.dueDate ?? right.endDate ?? DateTime(9999);
        final date = leftDate.compareTo(rightDate);
        if (date != 0) return date;
        final time = (left.dueTimeMinutes ?? 1440).compareTo(
          right.dueTimeMinutes ?? 1440,
        );
        return time != 0 ? time : left.id.compareTo(right.id);
      });
    }
    final palette = QhPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.75;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final sections = [
      _MatrixSection(
        quadrant: _Quadrant.importantUrgent,
        title: '重要且紧急',
        color: palette.highRed,
        background: palette.redSoft,
        tasks: buckets[_Quadrant.importantUrgent]!,
        today: today,
      ),
      _MatrixSection(
        quadrant: _Quadrant.importantLater,
        title: '重要不紧急',
        color: palette.primary,
        background: palette.primarySoft,
        tasks: buckets[_Quadrant.importantLater]!,
        today: today,
      ),
      _MatrixSection(
        quadrant: _Quadrant.urgentOnly,
        title: '不重要但紧急',
        color: palette.amber,
        background: palette.amberSoft,
        tasks: buckets[_Quadrant.urgentOnly]!,
        today: today,
      ),
      _MatrixSection(
        quadrant: _Quadrant.later,
        title: '不重要不紧急',
        color: palette.green,
        background: palette.greenSoft,
        tasks: buckets[_Quadrant.later]!,
        today: today,
      ),
    ];
    return Column(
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
                        onPressed: () => Scaffold.of(context).openDrawer(),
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
                    ],
                  ),
                ),
              ),
              if (_searchOpen) ...[
                Padding(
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                  child: QhSearchScopeControl(
                    allLists: _searchAllLists,
                    onChanged: (value) =>
                        setState(() => _searchAllLists = value),
                  ),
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
              : largeText || narrow
              ? ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    QhSpacing.xs,
                    QhSpacing.md,
                    112,
                  ),
                  itemCount: sections.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: QhSpacing.sm),
                  itemBuilder: (context, index) =>
                      sections[index].build(context, scrollable: false),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    QhSpacing.xs,
                    QhSpacing.md,
                    112,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: sections[0].build(
                                context,
                                scrollable: true,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: sections[1].build(
                                context,
                                scrollable: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: sections[2].build(
                                context,
                                scrollable: true,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: sections[3].build(
                                context,
                                scrollable: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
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

class _MatrixSection {
  const _MatrixSection({
    required this.quadrant,
    required this.title,
    required this.color,
    required this.background,
    required this.tasks,
    required this.today,
  });

  final _Quadrant quadrant;
  final String title;
  final Color color;
  final Color background;
  final List<Task> tasks;
  final DateTime today;

  Widget build(BuildContext context, {required bool scrollable}) {
    final palette = QhPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final list = tasks.isEmpty
        ? const SizedBox.shrink()
        : scrollable
        ? ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              84,
            ),
            itemCount: tasks.length,
            separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xxs),
            itemBuilder: (context, index) => _MatrixTaskCard(
              task: tasks[index],
              color: color,
              today: today,
              largeText: largeText,
            ),
          )
        : SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              QhSpacing.xs,
            ),
            child: Column(
              children: [
                for (var index = 0; index < tasks.length; index++) ...[
                  if (index > 0) const SizedBox(height: QhSpacing.xxs),
                  _MatrixTaskCard(
                    task: tasks[index],
                    color: color,
                    today: today,
                    largeText: largeText,
                  ),
                ],
              ],
            ),
          );
    return Material(
      key: ValueKey('matrix-${quadrant.name}'),
      color: background,
      borderRadius: BorderRadius.circular(QhRadii.xl),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.sm,
              QhSpacing.xs,
              QhSpacing.sm,
              QhSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: largeText ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: palette.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: QhSpacing.xxs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${tasks.length}',
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: palette.ink),
                  ),
                ),
              ],
            ),
          ),
          if (scrollable) Expanded(child: list) else list,
        ],
      ),
    );
  }
}

class _MatrixTaskCard extends StatelessWidget {
  const _MatrixTaskCard({
    required this.task,
    required this.color,
    required this.today,
    required this.largeText,
  });

  final Task task;
  final Color color;
  final DateTime today;
  final bool largeText;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    String formatSchedule() {
      final start = task.dueDate ?? task.endDate;
      if (start == null) return '';
      final startDate = dateOnly(start);
      final startTime = task.dueDate != null
          ? task.dueTimeMinutes
          : task.endTimeMinutes;
      var label = taskRowDateLabel(startDate, today);
      if (startTime != null) label = '$label ${formatWallTime(startTime)}';
      final end = task.endDate;
      if (end != null) {
        final endDate = dateOnly(end);
        if (endDate != startDate) {
          var endLabel = taskRowDateLabel(endDate, today);
          if (task.endTimeMinutes != null) {
            endLabel = '$endLabel ${formatWallTime(task.endTimeMinutes!)}';
          }
          return '$label – $endLabel';
        }
        if (task.endTimeMinutes != null &&
            task.endTimeMinutes != task.dueTimeMinutes) {
          return '$label–${formatWallTime(task.endTimeMinutes!)}';
        }
      }
      return label;
    }

    final schedule = formatSchedule();
    final metadata = [
      if (schedule.isNotEmpty) schedule,
      if (task.priority != TaskPriority.none) '${task.priority.label}优先级',
    ].join(' · ');
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showTaskEntry(context, task),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: QhControl.minTouch),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: QhSpacing.xs),
                child: Container(
                  width: 3,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.xs,
                    QhSpacing.xxs,
                    QhSpacing.xs,
                    QhSpacing.xxs,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        task.title,
                        maxLines: largeText ? 6 : 2,
                        overflow: TextOverflow.clip,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (metadata.isNotEmpty)
                        Text(
                          metadata,
                          maxLines: largeText ? 4 : 2,
                          overflow: TextOverflow.clip,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    final tags = widget.organizer.tags
        .where(
          (tag) =>
              !tag.deleted &&
              (_projectId == '全部' || tag.projectId == _projectId),
        )
        .toList(growable: false);
    if (_tagId != '全部' && !tags.any((tag) => tag.id == _tagId)) {
      _tagId = '全部';
    }
    return SafeArea(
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
                      '筛选',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭筛选',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.md,
                  QhSpacing.lg,
                  QhSpacing.md,
                ),
                children: [
                  _MatrixFilterSection(
                    title: '来源/分类',
                    children: [
                      ChoiceChip(
                        key: const ValueKey('matrix-filter-all'),
                        label: const Text('全部来源'),
                        selected: _categoryIds.isEmpty,
                        onSelected: (_) => setState(() => _categoryIds = {}),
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
                  const SizedBox(height: QhSpacing.md),
                  _MatrixFilterSection(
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
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: QhSpacing.md),
                    _MatrixFilterSection(
                      title: '标签',
                      children: [
                        ChoiceChip(
                          label: const Text('全部标签'),
                          selected: _tagId == '全部',
                          onSelected: (_) => setState(() => _tagId = '全部'),
                        ),
                        for (final tag in tags)
                          ChoiceChip(
                            label: Text('#${tag.name}'),
                            selected: _tagId == tag.id,
                            onSelected: (_) => setState(() => _tagId = tag.id),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: QhSpacing.md),
                  _MatrixFilterSection(
                    title: '优先级',
                    children: [
                      ChoiceChip(
                        label: const Text('全部优先级'),
                        selected: _priority == '全部',
                        onSelected: (_) => setState(() => _priority = '全部'),
                      ),
                      for (final priority in TaskPriority.values)
                        ChoiceChip(
                          label: Text(priority.label),
                          selected: _priority == priority.wireValue,
                          onSelected: (_) =>
                              setState(() => _priority = priority.wireValue),
                        ),
                    ],
                  ),
                ],
              ),
            ),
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
                      _categoryIds = {};
                      _projectId = '全部';
                      _tagId = '全部';
                      _priority = '全部';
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
        ),
      ),
    );
  }
}

class _MatrixFilterSection extends StatelessWidget {
  const _MatrixFilterSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: QhSpacing.xs),
        Wrap(
          spacing: QhSpacing.xs,
          runSpacing: QhSpacing.xs,
          children: children,
        ),
      ],
    );
  }
}
