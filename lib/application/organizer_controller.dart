import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/task_repository.dart';
import '../domain/models/organizer.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';
import '../domain/services/list_template.dart';
import 'task_controller.dart';

const defaultBoardColumns = <BoardColumn>[
  BoardColumn(id: 'doing', name: '进行中', sort: 0, isFixed: true),
  BoardColumn(id: 'short_term', name: '短期', sort: 10),
  BoardColumn(id: 'long_term', name: '长期', sort: 20),
  BoardColumn(id: 'completed', name: '已完成', sort: 100, isFixed: true),
  BoardColumn(id: 'abandoned', name: '放弃', sort: 110, isFixed: true),
];

class OrganizerStoreState {
  const OrganizerStoreState({
    required this.dayPlans,
    required this.templates,
    required this.boardColumns,
    required this.folders,
    required this.tags,
    required this.filters,
  });

  final List<OrganizerDocument> dayPlans;
  final List<OrganizerDocument> templates;
  final List<OrganizerDocument> boardColumns;
  final List<ProjectFolder> folders;
  final List<TaskTag> tags;
  final List<SavedTaskFilter> filters;

  List<DayPlanItem> dayPlanFor(DateTime date) {
    final id = isoDate(date);
    final document = dayPlans.where((item) => item.id == id).firstOrNull;
    final raw = document?.data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((value) => DayPlanItem.fromJson(Map<String, dynamic>.from(value)))
        .where((item) => item.taskId.isNotEmpty)
        .toList(growable: false);
  }

  List<BoardColumn> columnsFor(String projectId) {
    final document = boardColumns
        .where((item) => item.id == projectId)
        .firstOrNull;
    final raw = document?.data['columns'];
    if (raw is! List || raw.isEmpty) return defaultBoardColumns;
    final columns = raw
        .whereType<Map>()
        .map((value) => BoardColumn.fromJson(Map<String, dynamic>.from(value)))
        .where((column) => column.id.isNotEmpty && column.name.isNotEmpty)
        .toList();
    columns.sort((left, right) {
      final sort = left.sort.compareTo(right.sort);
      return sort != 0 ? sort : left.id.compareTo(right.id);
    });
    return columns.isEmpty ? defaultBoardColumns : columns;
  }
}

class OrganizerController extends Notifier<OrganizerStoreState> {
  late TaskRepository _repository;

  @override
  OrganizerStoreState build() {
    _repository = ref.watch(taskRepositoryProvider);
    return _read();
  }

  OrganizerStoreState _read() {
    return OrganizerStoreState(
      dayPlans: _repository.listOrganizerDocuments('dayPlan'),
      templates: _repository.listOrganizerDocuments('listTemplate'),
      boardColumns: _repository.listOrganizerDocuments('boardColumns'),
      folders: _repository.listProjectFolders(),
      tags: _repository.listTags(),
      filters: _repository.listSavedFilters(),
    );
  }

  void refresh() {
    state = _read();
  }

  void saveDayPlan(DateTime date, List<DayPlanItem> items) {
    _repository.saveOrganizerDocument(
      kind: 'dayPlan',
      id: isoDate(date),
      data: {
        'items': items.map((item) => item.toJson()).toList(growable: false),
      },
    );
    state = _read();
  }

  void saveTemplate(String id, Map<String, dynamic> data) {
    _repository.saveOrganizerDocument(kind: 'listTemplate', id: id, data: data);
    state = _read();
  }

  void captureProjectTemplate({
    required String projectId,
    required String name,
    required DateTime baseDate,
  }) {
    final tasks = _repository.listActive().where(
      (task) => task.projectId == projectId && !task.completed,
    );
    final data = ListTemplateService.capture(
      name: name,
      tasks: tasks,
      baseDate: baseDate,
    );
    saveTemplate(const Uuid().v4(), data);
  }

  TaskProject applyTemplate(
    String templateId, {
    required String projectName,
    required DateTime baseDate,
  }) {
    final template = state.templates
        .where((document) => document.id == templateId)
        .firstOrNull;
    if (template == null) {
      throw const ListTemplateException('模板已不可用');
    }
    final project = _repository.createProject(name: projectName);
    const uuid = Uuid();
    final drafts = ListTemplateService.instantiate(
      data: template.data,
      projectId: project.id,
      baseDate: baseDate,
      newId: uuid.v4,
    );
    _repository.createTasksWithIds(drafts);
    ref.read(taskControllerProvider.notifier).refresh();
    state = _read();
    return project;
  }

  void saveBoardColumns(String projectId, List<BoardColumn> columns) {
    _repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: projectId,
      data: {
        'columns': columns
            .map((column) => column.toJson())
            .toList(growable: false),
      },
    );
    state = _read();
  }

  ProjectFolder saveFolder({
    String? id,
    required String name,
    String parentId = '',
    String icon = '📂',
  }) {
    final folder = _repository.saveProjectFolder(
      id: id,
      name: name,
      parentId: parentId,
      icon: icon,
    );
    state = _read();
    return folder;
  }

  void deleteFolder(String id) {
    _repository.deleteProjectFolder(id);
    ref.read(taskControllerProvider.notifier).refresh();
    state = _read();
  }

  void setFolderCollapsed(String id, bool collapsed) {
    _repository.toggleProjectFolderCollapsed(id, collapsed);
    state = _read();
  }

  List<TaskTag> tagsFor(String projectId) {
    return state.tags
        .where((tag) => tag.projectId == projectId && !tag.deleted)
        .toList(growable: false);
  }

  TaskTag saveTag({
    String? id,
    required String projectId,
    required String name,
    String color = '#4D6EF5',
  }) {
    final tag = _repository.saveTag(
      id: id,
      projectId: projectId,
      name: name,
      color: color,
    );
    if (id != null) ref.read(taskControllerProvider.notifier).refresh();
    state = _read();
    return tag;
  }

  TaskTag deleteTag(String id) {
    final tag = _repository.deleteTag(id);
    ref.read(taskControllerProvider.notifier).refresh();
    state = _read();
    return tag;
  }

  SavedTaskFilter saveFilter({
    String? id,
    required String name,
    required TaskFilterCriteria criteria,
  }) {
    final filter = _repository.saveSavedFilter(
      id: id,
      name: name,
      criteria: criteria,
    );
    state = _read();
    return filter;
  }

  SavedTaskFilter deleteFilter(String id) {
    final filter = _repository.deleteSavedFilter(id);
    state = _read();
    return filter;
  }
}

final organizerControllerProvider =
    NotifierProvider<OrganizerController, OrganizerStoreState>(
      OrganizerController.new,
    );
