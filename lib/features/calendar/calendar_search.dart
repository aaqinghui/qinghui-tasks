// Calendar search matching, result presentation and workspace links.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarSearch on _CalendarPageState {
  bool _matchesQuery(Task task, String query, Map<String, String> tagNames) {
    final normalized = query.toLowerCase();
    return task.title.toLowerCase().contains(normalized) ||
        task.note.toLowerCase().contains(normalized) ||
        task.url.toLowerCase().contains(normalized) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(normalized),
        ) ||
        task.labels.any((label) {
          final name = tagNames[label] ?? label;
          return name.toLowerCase().contains(
            normalized.startsWith('#') ? normalized.substring(1) : normalized,
          );
        });
  }

  Widget _buildSearchResults(
    BuildContext context, {
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required AppPreferences preferences,
    required List<Task> rangeTasks,
    required String query,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final pool = _searchAllLists
        ? store.tasks
              .where((task) => !task.deleted && !task.purged)
              .toList(growable: false)
        : rangeTasks;
    final results =
        pool
            .where((task) => _matchesQuery(task, query, tagNames))
            .toList(growable: false)
          ..sort((left, right) {
            final leftDate = left.dueDate ?? left.endDate;
            final rightDate = right.dueDate ?? right.endDate;
            if (leftDate == null && rightDate == null) {
              return left.title.compareTo(right.title);
            }
            if (leftDate == null) return 1;
            if (rightDate == null) return -1;
            final date = leftDate.compareTo(rightDate);
            return date != 0 ? date : left.title.compareTo(right.title);
          });
    final normalized = query.toLowerCase();
    final tagQuery = normalized.startsWith('#')
        ? normalized.substring(1)
        : normalized;
    final projects = _searchAllLists
        ? [...store.projects, ...store.archivedProjects]
              .where(
                (project) => store
                    .project(project.id)
                    .name
                    .toLowerCase()
                    .contains(normalized),
              )
              .toList(growable: false)
        : const <TaskProject>[];
    final tags = _searchAllLists && tagQuery.isNotEmpty
        ? organizer.tags
              .where(
                (tag) =>
                    !tag.deleted && tag.name.toLowerCase().contains(tagQuery),
              )
              .toList(growable: false)
        : const <TaskTag>[];
    if (results.isEmpty && projects.isEmpty && tags.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.search_off_rounded,
        title: '没有找到结果',
        message: '换个关键词再试试',
      );
    }
    final palette = QhPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        112,
      ),
      children: [
        if (results.isNotEmpty) ...[
          QhGroupHeading(
            title: '任务',
            count: results.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final task in results)
                ListTile(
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
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (projects.isNotEmpty) ...[
          QhGroupHeading(
            title: '清单',
            count: projects.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final project in projects)
                ListTile(
                  leading: const Icon(Symbols.folder_open_rounded),
                  title: Text(store.project(project.id).name),
                  subtitle: project.archived ? const Text('已归档') : null,
                  onTap: () => _openSearchProject(project),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (tags.isNotEmpty) ...[
          QhGroupHeading(
            title: '标签',
            count: tags.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final tag in tags)
                ListTile(
                  leading: const Icon(Symbols.label_rounded),
                  title: Text('#${tag.name}'),
                  subtitle: Text(store.project(tag.projectId).name),
                  onTap: () => _openSearchTag(tag),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _openSearchProject(TaskProject project) {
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

  void _openSearchTag(TaskTag tag) {
    _closeSearch();
    ref
        .read(taskTagFilterRequestProvider.notifier)
        .request(tag.projectId, tag.id);
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }
}
