// Personal JSON backup codec for tasks, metadata and organizer documents.
// Decoding validates dates, resolves legacy Android tag ids and keeps damaged
// backups out of SQLite. Imports are additive and run in one repository transaction.
// Never writes credentials, API keys or synchronization session state.
import 'dart:convert';
import '../repositories/nickname_repository.dart';
import 'package:uuid/uuid.dart';
import '../../domain/models/habit.dart';
import '../../domain/models/main_navigation.dart';
import '../repositories/navigation_repository.dart';
import '../../domain/models/matrix_rules.dart';
import '../repositories/habit_repository.dart';

import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/transfer/ics_codec.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/tag_references.dart';
import '../../domain/services/system_timezone.dart';
import '../repositories/task_repository.dart';
import '../sync/history_bundle.dart';

part 'backup_models.dart';
part 'habit_backup.dart';
part 'matrix_backup.dart';

/// Encodes and decodes the versioned personal backup format.
class BackupService {
  BackupService(this._repository);

  static const format = 'qinghui.tasks.backup';
  static const version = 1;
  static const profileVersion = 5;
  static const maxBytes = 25 * 1024 * 1024;
  static const maxTasks = 100000;
  static const maxFileCalendars = 256;
  static const _reservedBackupKeys = {
    'projectFolders',
    'taskFilters',
    'history',
    'fileCalendars',
    'profile',
    'matrixRules',
    'habitData',
    'habitNotes',
    'habitPreferences',
    'navigationPreferences',
    'format',
    'version',
  };

  // Legacy v2 readers expect one of three independent extensions. v3
  // already means history plus habits. Keep those exports compatible,
  // and require a v4 reader for transfer data alongside another extension.
  static int _layout({
    bool matrix = false,
    required bool history,
    required bool habits,
    required bool transfer,
    bool navigation = false,
    bool profile = false,
  }) {
    if (navigation || profile || matrix) return profileVersion;
    if (transfer && (history || habits)) return 4;
    if (history && habits) return 3;
    return history || habits || transfer ? 2 : version;
  }

  static bool _requiresTransfer(Task t) {
    final instances = t.repeatConfig['instances'];
    return !t.scheduleReminderEnabled ||
        t.reminders.any((r) => r.anchor != 'scheduled') ||
        (instances is Map &&
            instances.values.any(
              (v) => v is Map && v.containsKey('scheduleReminderEnabled'),
            ));
  }

  final TaskRepository _repository;

  String exportJson({
    Set<String> fileIds = const {},
    bool includeHistory = false,
    bool includeHistoryText = false,
    bool includeHabitNotes = false,
    bool includeHabitPreferences = false,
    bool includeNickname = false,
    bool includeNavigation = false,
  }) {
    final nav = includeNavigation
        ? NavigationRepository(_repository.habits.database).current
        : null;
    if (includeNavigation && nav == null) {
      throw const BackupException('主导航尚未初始化');
    }
    final habits = HabitBackup.encode(
      _repository.habits,
      notes: includeHabitNotes,
      preferences: includeHabitPreferences,
    );
    if (fileIds.length > maxFileCalendars) {
      throw const BackupException('一次最多备份 256 个文件日历，请分批勾选');
    }
    final files = _repository.selectedCalendars(fileIds);
    if (files.length != fileIds.length) {
      throw const BackupException('所选日历已发生变化，请重新选择');
    }
    final tasks = _repository.listAllForBackup();
    if (tasks.any((t) => t.hasUnsupportedRule)) {
      throw const BackupException('有无法识别的重复规则，请先修复或升级后再导出');
    }
    if (tasks.length > maxTasks) {
      throw const BackupException('任务数量超过备份支持范围');
    }
    final extras = _repository.readBackupExtras();
    final savedFilters = _repository.listSavedFilters(includeDeleted: true);
    final projectFolders = _repository.listProjectFolders();
    final legacyFolders = extras['projectFolders'];
    final legacyFilters = extras['taskFilters'];
    final nickname = includeNickname
        ? NicknameRepository(_repository).value
        : null;
    final matrix = _repository.matrix.read();
    final referencedTags = _matrixTagIds(matrix.rules);
    if (matrix.readOnly) throw const BackupException('矩阵方案损坏，请修复后再备份');
    final root = <String, Object?>{
      if (matrix.exists) 'matrixRules': matrix.rules.json,
      'format': format,
      if (nickname != null) 'profile': {'nickname': nickname},
      'version': _layout(
        matrix: matrix.exists,
        history: includeHistory,
        navigation: nav != null,
        profile: nickname != null,
        habits: habits.isNotEmpty,
        transfer: files.isNotEmpty || tasks.any(_requiresTransfer),
      ),
      ...habits,
      if (nav != null) 'navigationPreferences': {'version': 1, ...nav.toJson()},
      if (includeHistory)
        'history': _repository
            .historyBundle(includeText: includeHistoryText)
            .pack(),
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      if (files.isNotEmpty) 'fileCalendars': files,
      'tasks': tasks.map(_taskToBackup).toList(growable: false),
      'categories': _repository
          .listCategories(includeDeleted: true)
          .map(
            (category) => {
              'id': category.id,
              'name': category.name,
              'color': category.color,
              'icon': category.icon,
              'version': category.version,
              'updatedAt': category.updatedAt,
              'deletedAt': category.deletedAt,
            },
          )
          .toList(growable: false),
      'projects': _repository
          .listProjects(includeArchived: true)
          .map(
            (project) => {
              'id': project.id,
              'name': project.name,
              'color': project.color,
              'icon': project.icon,
              'sort': project.sortOrder,
              'folderId': project.folderId,
              'archived': project.archived,
              'modifiedAt': project.updatedAt,
              'tags': _repository
                  .listTags(
                    projectId: project.id,
                    includeDeleted: matrix.exists,
                  )
                  .where(
                    (tag) => !tag.deleted || referencedTags.contains(tag.id),
                  )
                  .map(
                    (tag) => {
                      'id': tag.id,
                      'name': tag.name,
                      'color': tag.color,
                      if (tag.deleted) 'deleted': true,
                    },
                  )
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
      'kanbanStatuses': const [],
      'projectFolders': projectFolders.isNotEmpty
          ? projectFolders
                .map(
                  (folder) => {
                    'id': folder.id,
                    'name': folder.name,
                    'sort': folder.sortOrder,
                    'parentId': folder.parentId,
                    'icon': folder.icon,
                    'collapsed': folder.collapsed,
                  },
                )
                .toList(growable: false)
          : legacyFolders is List
          ? legacyFolders
          : const [],
      'taskFilters': savedFilters.isNotEmpty
          ? savedFilters
                .map(
                  (filter) => {
                    'id': filter.id,
                    'name': filter.name,
                    'criteria': filter.criteria.toJson(),
                    'updatedAt': filter.updatedAt,
                    'version': filter.version,
                    'deleted': filter.deleted,
                  },
                )
                .toList(growable: false)
          : legacyFilters is List
          ? legacyFilters
          : const [],
    };
    for (final entry in extras.entries) {
      if (_reservedBackupKeys.contains(entry.key)) continue;
      root[entry.key] = entry.value;
    }
    _overlayOrganizer(root);
    final encoded = const JsonEncoder.withIndent('  ').convert(root);
    if (utf8.encode(encoded).length > maxBytes) {
      throw const BackupException('备份文件将超过 25 MB');
    }
    return encoded;
  }

  // Resolve the entire import before inserting references or queuing writes.
  // IDs win within one project, a single live name match may reuse a local ID.
  ({Map<String, String> ids, TagResolver resolve}) _tagTargets(
    List<TaskTag> incoming,
    Set<String> matrixTags,
  ) {
    final inactive = <String>{};
    // Interpret legacy names using the source snapshot. A destination may
    // have renamed the original tag and reused its name for another ID.
    final sourceOwners = {for (final tag in incoming) tag.id: tag.projectId};
    final sourceNames = <(String, String), String>{};
    for (final tag in incoming) {
      if (tag.deleted) continue;
      final key = (tag.projectId, tag.name.trim().toLowerCase());
      if (sourceNames.containsKey(key) && sourceNames[key] != tag.id) {
        throw BackupException('备份中的标签“${tag.name}”在同一清单中重名，未导入');
      }
      sourceNames[key] = tag.id;
    }
    final existing = _repository.listTags(includeDeleted: true);
    final byId = {for (final tag in existing) tag.id: tag};
    final byName = <(String, String), List<TaskTag>>{};
    for (final tag in existing) {
      (byName[(tag.projectId, tag.name.trim().toLowerCase())] ??= []).add(tag);
    }
    final mapping = <String, String>{};
    for (final tag in incoming) {
      final name = (tag.projectId, tag.name.trim().toLowerCase());
      final same = byId[tag.id];
      if (matrixTags.contains(tag.id) &&
          (tag.deleted || same?.deleted == true) &&
          (same == null || same.projectId == tag.projectId && same.deleted)) {
        inactive.add(tag.id);
        mapping[tag.id] = tag.id;
        continue;
      }
      if (same != null) {
        if (same.projectId != tag.projectId || same.deleted != tag.deleted) {
          throw BackupException('标签“${tag.name}”的归属或删除状态冲突，未导入');
        }
        mapping[tag.id] = same.id;
        continue;
      }
      final candidates = byName[name] ?? const <TaskTag>[];
      // Deleted and re-created tags in the same backup are distinct ids.
      // A tombstone never claims the active tag's name or revives its links.
      if (tag.deleted &&
          candidates.every((t) => sourceOwners[t.id] == tag.projectId)) {
        mapping[tag.id] = tag.id;
        byId[tag.id] = tag;
        continue;
      }
      final live = candidates.where((t) => !t.deleted).toList();
      if (candidates.isNotEmpty) {
        if (live.length != 1 || tag.deleted) {
          throw BackupException('标签“${tag.name}”有重名或删除冲突，未导入');
        }
        mapping[tag.id] = live.single.id;
      } else {
        mapping[tag.id] = tag.id;
        byId[tag.id] = tag;
        byName[name] = [tag];
      }
    }
    // An ID match and a name match can independently select the same
    // destination. Validate injectivity only after resolving every source.
    final claimed = <String>{};
    for (final tag in incoming) {
      if (!claimed.add(mapping[tag.id]!)) {
        throw BackupException(
          '多个不同的来源标签指向同一标签“${byId[mapping[tag.id]]?.name ?? tag.name}”，请处理重名后再导入',
        );
      }
    }
    String? resolve(String owner, String value) {
      final source = sourceOwners[value] == owner
          ? value
          : sourceNames[(owner, value.trim().toLowerCase())];
      if (inactive.contains(source)) return null;
      return source == null ? value : mapping[source]!;
    }

    return (ids: mapping, resolve: resolve);
  }

  BackupImportResult importJson(
    String raw, {
    bool save = true,
    bool restoreHabitPreferences = false,
    bool restoreNickname = false,
    bool restoreNavigation = false,
    bool restoreMatrix = true,
    bool duplicateMatrix = false,
  }) {
    final decoded = decode(raw, preserveTagIds: true);
    final referencedTags = _matrixTagIds(decoded.matrix);
    if (!save) {
      final targets = _tagTargets(decoded.metadata.tags, referencedTags);
      final current = _repository.matrix.read();
      final merged = decoded.matrix != null && restoreMatrix
          ? _matrixImport(decoded, targets.ids, duplicateMatrix)
          : null;
      final added = merged == null
          ? 0
          : merged.profiles.length - current.rules.profiles.length;
      return BackupImportResult(
        matrixChanged:
            merged != null &&
            (!current.exists || merged.encoded != current.rules.encoded),
        matrixAdded: added,
        matrixSkipped: (decoded.matrix?.profiles.length ?? 0) - added,
        imported: decoded.tasks.length,
        skipped: 0,
        importedHabits: decoded.habits.count - decoded.habits.duplicates,
        skippedHabits: decoded.habits.duplicates,
      );
    }
    return _repository.runInTransaction(() {
      final plan = _tagTargets(decoded.metadata.tags, referencedTags);
      final tagIds = plan.ids;
      if (restoreNickname && decoded.nickname != null) {
        NicknameRepository(_repository).edit(decoded.nickname!, imported: true);
      }
      final merged = decoded.matrix != null && restoreMatrix
          ? _matrixImport(decoded, tagIds, duplicateMatrix)
          : null;
      _repository.saveBackupExtras(decoded.extras);
      for (final category in decoded.metadata.categories) {
        _repository.importCategory(category);
      }
      for (final folder in decoded.metadata.folders) {
        _repository.importProjectFolder(folder);
      }
      for (final tag in decoded.metadata.tags) {
        if (tagIds[tag.id] == tag.id) _repository.importTagMetadata(tag);
      }
      for (final filter in decoded.metadata.filters) {
        final id = tagIds[filter.criteria.tagId];
        _repository.importSavedFilter(
          id == null
              ? filter
              : filter.copyWith(
                  criteria: TaskFilterCriteria.fromJson({
                    ...filter.criteria.toJson(),
                    'tagId': id,
                  }),
                ),
        );
      }
      final freshProjects = <String>{};
      for (final project in decoded.metadata.projects) {
        final inserted = _repository.ensureProjectMetadata(
          id: project.id,
          name: project.name,
          color: project.color,
          sortOrder: project.sortOrder,
          archived: project.archived,
          folderId: project.folderId,
        );
        if (inserted) {
          freshProjects.add(project.id);
          _repository.enqueueImportedProject(project);
        }
      }
      for (final entry in decoded.organizer) {
        _repository.importOrganizerDocument(
          kind: entry.kind,
          id: entry.id,
          data: entry.data,
          updatedAtMs: entry.updatedAt,
        );
      }
      var importedCalendars = 0;
      for (final file in decoded.calendars) {
        if (_repository.appendCalendar(file)) importedCalendars++;
      }
      final fresh = decoded.history == null
          ? <String>{}
          : {
              for (final t in decoded.tasks)
                if (_repository.findById(t.id) == null) t.id,
            };
      final imported = _repository.importTasks([
        for (final task in decoded.tasks) resolveTaskTags(task, plan.resolve),
      ]);
      if (decoded.history != null) {
        _repository.mergeHistory(
          decoded.history!,
          importedIds: fresh,
          importedProjects: freshProjects,
        );
      }
      final nav = NavigationRepository(_repository.habits.database);
      final restore = restoreNavigation ? decoded.navigation : null;
      final oldPosition = restoreHabitPreferences
          ? decoded.habits.rows
                .where((f) => f.type == 'setting' && f.id == 'tabPosition')
                .firstOrNull
          : null;
      final layout =
          restore ??
          (oldPosition == null
              ? null
              : nav.current?.withPosition(oldPosition.value['value'] as int));
      final navigationChanged =
          layout != null &&
          jsonEncode(layout.toJson()) != jsonEncode(nav.current?.toJson());
      if (navigationChanged) nav.restoreLocal(layout);
      final store = _repository.matrix;
      final current = store.read();
      final matrixAdded = merged == null
          ? 0
          : merged.profiles.length - current.rules.profiles.length;
      final matrixChanged =
          merged != null &&
          store.save(merged, expected: current.revision) != current.revision;
      final (added, skipped, prefs) = decoded.habits.restore(
        _repository.habits,
        preferences: restoreHabitPreferences,
      );
      return BackupImportResult(
        imported: imported.imported,
        matrixChanged: matrixChanged,
        matrixAdded: matrixAdded,
        matrixSkipped: (decoded.matrix?.profiles.length ?? 0) - matrixAdded,
        skipped: imported.skipped,
        importedCalendars: importedCalendars,
        importedHabits: added,
        skippedHabits: skipped,
        habitSettings: prefs + (oldPosition == null ? 0 : 1),
        navigationChanged: navigationChanged,
      );
    });
  }

  // A readable legacy preview may resolve IDs to names. Import must keep
  // the IDs shared by restored filters, tag metadata and task relations.
  BackupDecodeResult decode(String raw, {bool preserveTagIds = false}) {
    final bytes = utf8.encode(raw);
    if (bytes.isEmpty) throw const BackupException('备份文件为空');
    if (bytes.length > maxBytes) {
      throw const BackupException('备份文件超过 25 MB');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BackupException('备份文件不是有效的 JSON');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != format ||
        !const {
          version,
          2,
          3,
          4,
          profileVersion,
        }.contains(decoded['version'])) {
      throw const BackupException('这不是受支持的清辉清单备份');
    }
    NavigationLayout? navigation;
    if (decoded.containsKey('navigationPreferences')) {
      final part = decoded['navigationPreferences'];
      if (part is! Map<String, dynamic> || part['version'] != 1) {
        throw const BackupException('导航备份版本不兼容');
      }
      try {
        navigation = NavigationLayout.parse({...part}..remove('version'));
      } on FormatException {
        throw const BackupException('主导航备份损坏或包含不支持的页面');
      }
    }
    MatrixRules? matrix;
    if (decoded.containsKey('matrixRules')) {
      try {
        matrix = MatrixRules.parse(decoded['matrixRules']);
      } on FormatException catch (e) {
        throw BackupException('矩阵方案无法导入：${e.message}');
      }
    }
    final hasHistory = decoded.containsKey('history');
    final hasHabits = decoded.containsKey('habitData');
    final layout = decoded['version'];
    final data = decoded['profile'];
    String? nickname;
    if (decoded.containsKey('profile')) {
      if (data is! Map ||
          data.length != 1 ||
          data['nickname'] is! String ||
          !NicknameRepository.valid(data['nickname'])) {
        throw const BackupException('备份昵称无效');
      }
      nickname = data['nickname'];
    }
    if (!hasHabits &&
        (decoded.containsKey('habitNotes') ||
            decoded.containsKey('habitPreferences'))) {
      throw const BackupException('备份版本与数据分卷不一致，未导入');
    }
    HistoryBundle? history;
    if (hasHistory) {
      try {
        history = HistoryBundle.unpack(decoded['history']);
      } on Object {
        throw const BackupException('历史记录分卷损坏或版本不兼容，未导入');
      }
    }
    final rawTasks = decoded['tasks'];
    if (rawTasks is! List) throw const BackupException('备份缺少任务数据');
    if (rawTasks.length > maxTasks) {
      throw const BackupException('备份中的任务数量过多');
    }
    final tags = _tagsFromProjects(decoded['projects']);
    final tagNames = <String, String>{
      for (final tag in tags) '${tag.projectId}\u0000${tag.id}': tag.name,
    };
    final tasks = <Task>[];
    for (var index = 0; index < rawTasks.length; index++) {
      final value = rawTasks[index];
      if (value is! Map) {
        throw BackupException('第 ${index + 1} 条任务格式错误');
      }
      tasks.add(
        _taskFromBackup(
          Map<String, dynamic>.from(value),
          tagNames: preserveTagIds ? const {} : tagNames,
        ),
      );
    }
    final calendars = <Map<String, dynamic>>[];
    final rawCalendars = decoded['fileCalendars'];
    final hasFiles = decoded.containsKey('fileCalendars');
    if (layout !=
        _layout(
          matrix: matrix != null,
          history: hasHistory,
          navigation: navigation != null,
          profile: nickname != null,
          habits: hasHabits,
          transfer: hasFiles || tasks.any(_requiresTransfer),
        )) {
      throw const BackupException('备份版本与数据分卷不一致，未导入');
    }
    if (hasFiles) {
      if (rawCalendars is! List || rawCalendars.length > maxFileCalendars) {
        throw const BackupException('日历备份版本或数量不受支持');
      }
      final ids = <String>{};
      for (final entry in rawCalendars) {
        if (entry is! Map<String, dynamic> ||
            entry['id'] is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(entry['id']) ||
            !ids.add(entry['id']) ||
            entry['name'] is! String ||
            entry['content'] is! String ||
            entry['color'] is! String ||
            !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(entry['color']) ||
            !const {
              'calendar',
              'tasks',
              'hidden',
            }.contains(entry['visibility'])) {
          throw const BackupException('文件日历信息损坏');
        }
        try {
          final parsed = IcsCodec.parse(entry['content']);
          if (parsed.issues.isNotEmpty) {
            throw const BackupException('文件日历中的日程不完整');
          }
          calendars.add({
            'id': entry['id'],
            'name': entry['name'],
            'visibility': entry['visibility'],
            'color': entry['color'],
            'content': parsed.content,
          });
        } on FormatException {
          throw const BackupException('文件日历内容损坏');
        }
      }
    }
    return BackupDecodeResult(
      nickname: nickname,
      matrix: matrix,
      history: history,
      navigation: navigation,
      habits: hasHabits
          ? HabitBackup.decode(decoded, _repository.habits)
          : const HabitBackup([], 0),
      calendars: calendars,
      tasks: tasks,
      metadata: BackupMetadata(
        categories: _categoriesFromBackup(decoded['categories']),
        projects: _projectsFromBackup(decoded['projects']),
        folders: _foldersFromBackup(decoded['projectFolders']),
        filters: _filtersFromBackup(decoded['taskFilters']),
        tags: tags,
      ),
      organizer: _organizerFromBackup(decoded),
      extras: {
        for (final key in const [
          'kanbanStatuses',
          'organizer',
          'dayPlans',
          'listTemplates',
          'boardColumns',
        ])
          if (decoded.containsKey(key)) key: decoded[key],
      },
    );
  }

  void _overlayOrganizer(Map<String, Object?> root) {
    final organizerByKey = <String, Map<String, Object?>>{};
    final existing = root['organizer'];
    if (existing is List) {
      for (final value in existing.whereType<Map>()) {
        final kind = value['kind'] as String?;
        final id = value['id'] as String?;
        if (kind == null || id == null || kind.isEmpty || id.isEmpty) continue;
        final data = value['data'];
        if (data is! Map) continue;
        organizerByKey['$kind:$id'] = {
          'kind': kind,
          'id': id,
          'updatedAt': value['updatedAt'] is int ? value['updatedAt'] : 0,
          'data': Map<String, dynamic>.from(data),
        };
      }
    }
    const legacyKeys = {
      'dayPlan': 'dayPlans',
      'listTemplate': 'listTemplates',
      'boardColumns': 'boardColumns',
    };
    for (final entry in legacyKeys.entries) {
      final kind = entry.key;
      final legacyKey = entry.value;
      final legacyById = <String, Map<String, Object?>>{};
      final previous = root[legacyKey];
      if (previous is List) {
        for (final value in previous.whereType<Map>()) {
          final id = value['id'] as String?;
          final data = value['data'];
          if (id == null || id.isEmpty || data is! Map) continue;
          legacyById[id] = {'id': id, 'data': Map<String, dynamic>.from(data)};
        }
      }
      for (final document in _repository.listOrganizerDocuments(kind)) {
        final entryValue = {
          'kind': kind,
          'id': document.id,
          'updatedAt': document.updatedAt.millisecondsSinceEpoch,
          'data': document.data,
        };
        organizerByKey['$kind:${document.id}'] = entryValue;
        legacyById[document.id] = {'id': document.id, 'data': document.data};
      }
      if (legacyById.isNotEmpty) {
        final values = legacyById.entries.toList()
          ..sort((left, right) => left.key.compareTo(right.key));
        root[legacyKey] = values.map((entry) => entry.value).toList();
      }
    }
    if (organizerByKey.isNotEmpty) {
      final values = organizerByKey.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key));
      root['organizer'] = values.map((entry) => entry.value).toList();
    }
  }

  List<BackupOrganizerEntry> _organizerFromBackup(Map<String, dynamic> root) {
    final byKey = <String, BackupOrganizerEntry>{};
    void add(String? kind, Object? raw) {
      if (kind == null ||
          !TaskRepository.organizerKinds.contains(kind) ||
          raw is! Map) {
        return;
      }
      final id = raw['id'] as String?;
      final data = raw['data'];
      if (id == null || id.isEmpty || data is! Map) return;
      byKey.putIfAbsent(
        '$kind:$id',
        () => BackupOrganizerEntry(
          kind: kind,
          id: id,
          data: Map<String, dynamic>.from(data),
          updatedAt: raw['updatedAt'] is int ? raw['updatedAt'] as int : 0,
        ),
      );
    }

    final organizer = root['organizer'];
    if (organizer is List) {
      for (final value in organizer) {
        if (value is! Map) continue;
        add(value['kind'] as String?, value);
      }
    }
    for (final entry in const {
      'dayPlans': 'dayPlan',
      'listTemplates': 'listTemplate',
      'boardColumns': 'boardColumns',
    }.entries) {
      final values = root[entry.key];
      if (values is! List) continue;
      for (final value in values) {
        if (value is! Map) continue;
        add(entry.value, value);
      }
    }
    return byKey.values.toList(growable: false);
  }

  Map<String, Object?> _taskToBackup(Task task) {
    return {
      'id': task.id,
      'title': task.title,
      'note': task.note,
      'checklistItemsJson': task.checklistItems.isEmpty
          ? ''
          : jsonEncode(
              task.checklistItems
                  .map(
                    (item) => {
                      'id': item.id,
                      'title': item.title,
                      'completed': item.completed,
                    },
                  )
                  .toList(growable: false),
            ),
      'tagIdsJson': task.labels.isEmpty ? '' : jsonEncode(task.labels),
      'dueDate': task.dueDate == null ? '' : isoDate(task.dueDate!),
      'deadlineDate': task.deadlineDate == null
          ? null
          : isoDate(task.deadlineDate!),
      'dueTime': task.dueTimeMinutes == null
          ? ''
          : formatWallTime(task.dueTimeMinutes!),
      'endDate': task.endDate == null ? '' : isoDate(task.endDate!),
      'endTime': task.endTimeMinutes == null
          ? ''
          : formatWallTime(task.endTimeMinutes!),
      'timezone': task.timezone,
      'allDay': task.allDay,
      'url': task.url,
      if (!task.scheduleReminderEnabled) 'scheduleReminderEnabled': false,
      if (task.reminders.any((r) => r.anchor != 'scheduled'))
        'reminderAnchors': task.reminders.map((r) => r.anchor).toList(),
      'reminderTimesJson': task.reminders.isEmpty
          ? ''
          : jsonEncode(
              task.reminders
                  .map((reminder) => formatWallTime(reminder.minuteOfDay))
                  .toList(growable: false),
            ),
      'repeatJson': task.repeats ? jsonEncode(_repeatConfig(task)) : '',
      'priority': task.priority.wireValue,
      'kanbanStatus': task.status == TaskStatus.cancelled
          ? 'abandoned'
          : task.kanbanColumnId,
      'categoryId': task.categoryId,
      'projectId': task.projectId,
      'parentId': task.parentId,
      'completed': task.completed,
      'completedAt': task.completedAt?.millisecondsSinceEpoch,
      'pinned': task.pinned,
      'sortOrder': task.sortOrder,
      'createdAt': task.createdAt.toUtc().toIso8601String(),
      'updatedAt': task.updatedAt.millisecondsSinceEpoch,
      'dirty': task.dirty,
      'deleted': task.deletedAt != null,
      'deletedAt': task.deletedAt?.millisecondsSinceEpoch,
      'purgedAt': task.purgedAt?.millisecondsSinceEpoch,
      'restorePending': false,
      'conflictRemoteJson': '',
      'conflictRemoteDeleted': false,
      'remoteJson': '',
      'baselineJson': '',
      'serverVersion': task.version,
      'serverRevision': 0,
      'updatedBy': '',
      'localVersion': task.version,
      'httpRemoteJson': '',
      'httpConflictRemoteJson': '',
      'httpConflictRemoteDeleted': false,
    };
  }

  Task _taskFromBackup(
    Map<String, dynamic> json, {
    Map<String, String> tagNames = const {},
  }) {
    final id = (json['id'] as String? ?? '').trim();
    final title = (json['title'] as String? ?? '').trim();
    if (id.isEmpty) throw const BackupException('备份中有任务缺少 ID');
    if (title.isEmpty) throw BackupException('任务 $id 缺少标题');
    final projectId = (json['projectId'] as String?)?.trim().isNotEmpty == true
        ? (json['projectId'] as String).trim()
        : 'inbox';
    final dueDate = _backupDate(json['dueDate'], id, 'dueDate');
    final endDate = _backupDate(json['endDate'], id, 'endDate');
    final deadlineDate = _backupDate(json['deadlineDate'], id, 'deadlineDate');
    final checklist = <TaskChecklistItem>[];
    final rawChecklist = _decodeJsonArray(json['checklistItemsJson']);
    for (var index = 0; index < rawChecklist.length; index++) {
      final value = rawChecklist[index];
      if (value is! Map) continue;
      final itemTitle = (value['title'] ?? value['text'] ?? '')
          .toString()
          .trim();
      if (itemTitle.isEmpty) continue;
      checklist.add(
        TaskChecklistItem(
          id: (value['id'] as String?)?.trim().isNotEmpty == true
              ? value['id'] as String
              : '$id:backup:checklist:$index',
          title: itemTitle,
          completed:
              (value['completed'] ??
                  value['isCompleted'] ??
                  const {
                    'completed',
                    'done',
                  }.contains(value['status']?.toString().toLowerCase())) ==
              true,
          sortOrder: index,
        ),
      );
    }
    final labels = <String>[];
    for (final entry in _decodeJsonArray(json['tagIdsJson'])) {
      final value =
          entry is Map &&
              entry['id'] is String &&
              (entry['id'] as String).trim().isNotEmpty
          ? entry['id']
          : entry;
      if (value is String && value.trim().isNotEmpty) {
        final raw = value.trim();
        labels.add(tagNames['$projectId\u0000$raw'] ?? raw);
      } else if (value is Map && value['name'] is String) {
        labels.add((value['name'] as String).trim());
      }
    }
    final reminders = <TaskReminder>[];
    if (json.containsKey('scheduleReminderEnabled') &&
        json['scheduleReminderEnabled'] is! bool) {
      throw const BackupException('排程提醒开关格式错误');
    }
    final rawReminders = _decodeJsonArray(json['reminderTimesJson']);
    final anchors = json['reminderAnchors'];
    if (anchors != null &&
        (anchors is! List ||
            anchors.length != rawReminders.length ||
            anchors.any((a) => a is! String || a.isEmpty || a.length > 64))) {
      throw const BackupException('提醒关联格式错误');
    }
    for (var index = 0; index < rawReminders.length; index++) {
      final reminder = rawReminders[index];
      final minutes = _parseWallTime(
        reminder is Map ? reminder['time'] : reminder,
      );
      if (minutes == null) continue;
      reminders.add(
        TaskReminder(
          id: '$id:backup:$index',
          minuteOfDay: minutes,
          anchor: anchors is List ? anchors[index] as String : 'scheduled',
        ),
      );
    }
    final completed = json['completed'] == true;
    final deleted = json['deleted'] == true;
    final rawKanban = json['kanbanStatus'] is String
        ? json['kanbanStatus'] as String
        : '';
    final cancelled = rawKanban == 'abandoned';
    final repeat = _decodeRepeat(json['repeatJson']);
    final completedOccurrences = <String>{};
    final instances = repeat['instances'];
    if (instances is Map) {
      for (final entry in instances.entries) {
        if (entry.value is Map && (entry.value as Map)['completed'] == true) {
          completedOccurrences.add(entry.key.toString());
        }
      }
    }
    final createdAt =
        _parseTime(json['createdAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final updatedAt =
        _parseTime(json['updatedAt']) ??
        DateTime.fromMillisecondsSinceEpoch(
          _intValue(json['updatedAt']) ?? 0,
          isUtc: true,
        );
    return Task(
      id: id,
      title: title,
      note: json['note'] as String? ?? '',
      projectId: projectId,
      categoryId: json['categoryId'] as String? ?? 'life',
      parentId: (json['parentId'] as String?)?.trim().isNotEmpty == true
          ? json['parentId'] as String
          : null,
      status: cancelled
          ? TaskStatus.cancelled
          : completed
          ? TaskStatus.completed
          : TaskStatus.open,
      priority: TaskPriority.fromWire(json['priority'] as String?),
      pinned: json['pinned'] == true,
      dueDate: dueDate,
      dueTimeMinutes: _parseWallTime(json['dueTime']),
      endDate: endDate,
      endTimeMinutes: _parseWallTime(json['endTime']),
      deadlineDate: deadlineDate,
      timezone: (json['timezone'] as String?)?.isNotEmpty == true
          ? json['timezone'] as String
          : systemTimezoneId(),
      sortOrder: _intValue(json['sortOrder'] ?? json['sort']) ?? 0,
      kanbanColumnId:
          rawKanban.isEmpty ||
              rawKanban == 'abandoned' ||
              rawKanban == 'completed'
          ? ''
          : rawKanban,
      repeatKind: TaskRepeatKind.fromWire(
        repeat['type'] as String? ?? repeat['frequency'] as String?,
      ),
      repeatInterval: _intValue(repeat['interval']) ?? 1,
      repeatUntil: _backupDate(
        repeat['until'] ?? repeat['untilDate'],
        id,
        'repeat.until',
      ),
      repeatConfig: repeat,
      completedOccurrences: completedOccurrences,
      createdAt: createdAt,
      updatedAt: updatedAt,
      completedAt: completed ? _parseTimeOrMillis(json['completedAt']) : null,
      deletedAt: deleted
          ? _parseTimeOrMillis(json['deletedAt'] ?? json['updatedAt'])
          : null,
      purgedAt: deleted ? _parseTimeOrMillis(json['purgedAt']) : null,
      labels: labels,
      checklistItems: checklist,
      scheduleReminderEnabled: json['scheduleReminderEnabled'] != false,
      reminders: reminders,
      url: json['url'] as String? ?? '',
    );
  }

  DateTime? _backupDate(Object? raw, String taskId, String field) {
    if (raw == null) return null;
    if (raw is! String) {
      throw BackupException('任务 $taskId 的 $field 日期无效');
    }
    final normalized = raw.trim();
    if (normalized.isEmpty) return null;
    final parsed = parseIsoDate(normalized);
    if (parsed == null || isoDate(parsed) != normalized) {
      throw BackupException('任务 $taskId 的 $field 日期无效：$normalized');
    }
    return parsed;
  }

  List<TaskCategory> _categoriesFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <TaskCategory>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = data['name'] as String? ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      result.add(
        TaskCategory(
          id: id,
          name: name,
          color: data['color'] as String? ?? '#4D6EF5',
          icon: data['icon'] as String? ?? '',
          sortOrder: _intValue(data['sortOrder']) ?? 0,
          version: _intValue(data['version']) ?? 1,
          updatedAt: _intValue(data['updatedAt']) ?? 0,
          deletedAt: _intValue(data['deletedAt']),
        ),
      );
    }
    return result;
  }

  List<TaskProject> _projectsFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <TaskProject>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = data['name'] as String? ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      result.add(
        TaskProject(
          id: id,
          name: name,
          color: data['color'] as String? ?? '#4772FA',
          icon: data['icon'] as String? ?? '',
          sortOrder: _intValue(data['sort'] ?? data['sortOrder']) ?? 0,
          archived: data['archived'] == true,
          folderId: data['folderId'] is String
              ? data['folderId'] as String
              : '',
          updatedAt: _intValue(data['modifiedAt']) ?? 0,
        ),
      );
    }
    return result;
  }

  List<ProjectFolder> _foldersFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <ProjectFolder>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = (data['name'] as String? ?? '').trim();
      if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
      final rawIcon = (data['icon'] as String? ?? '').trim();
      result.add(
        ProjectFolder(
          id: id,
          name: name,
          parentId: data['parentId'] is String
              ? data['parentId'] as String
              : '',
          icon: rawIcon.isEmpty ? '📂' : rawIcon,
          sortOrder: _intValue(data['sort'] ?? data['sortOrder']) ?? 0,
          collapsed: data['collapsed'] == true,
          version: _intValue(data['version']) ?? 1,
          updatedAt: _intValue(data['updatedAt']) ?? 0,
        ),
      );
    }
    return result;
  }

  List<SavedTaskFilter> _filtersFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <SavedTaskFilter>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = (data['name'] as String? ?? '').trim();
      if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
      final rawCriteria = data['criteria'];
      result.add(
        SavedTaskFilter(
          id: id,
          name: name,
          criteria: rawCriteria is Map
              ? TaskFilterCriteria.fromJson(
                  Map<String, dynamic>.from(rawCriteria),
                )
              : const TaskFilterCriteria(),
          updatedAt: _intValue(data['updatedAt']) ?? 0,
          version: _intValue(data['version']) ?? 1,
          deleted: data['deleted'] == true,
        ),
      );
    }
    return result;
  }

  List<TaskTag> _tagsFromProjects(Object? raw) {
    if (raw is! List) return const [];
    final result = <TaskTag>[];
    final seen = <String>{};
    for (final value in raw.whereType<Map>()) {
      final project = Map<String, dynamic>.from(value);
      final projectId = project['id'] as String? ?? '';
      final tags = project['tags'];
      if (projectId.isEmpty || tags is! List) continue;
      for (final tagValue in tags.whereType<Map>()) {
        final tag = Map<String, dynamic>.from(tagValue);
        final id = tag['id'] as String? ?? '';
        final name = (tag['name'] as String? ?? '').trim();
        if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
        result.add(
          TaskTag(
            id: id,
            projectId: projectId,
            name: name,
            color: tag['color'] as String? ?? '#4D6EF5',
            deleted: tag['deleted'] == true,
          ),
        );
      }
    }
    return result;
  }

  List<dynamic> _decodeJsonArray(Object? raw) {
    if (raw is! String || raw.trim().isEmpty || raw == 'null') return const [];
    try {
      final value = jsonDecode(raw);
      return value is List ? value : const [];
    } on FormatException {
      return const [];
    }
  }

  Map<String, dynamic> _decodeRepeat(Object? raw) {
    if (raw == null || raw is String && raw.trim().isEmpty) return const {};
    try {
      final value = raw is String ? jsonDecode(raw) : raw;
      if (value == null) return const {};
      // Native exports may wrap a clock in {time: ...}. Convert the
      // representation before validation, never discard a bad override.
      if (value is Map && value['instances'] is Map) {
        for (final entry in (value['instances'] as Map).values) {
          if (entry is! Map || entry['reminderTimes'] is! List) continue;
          entry['reminderTimes'] = [
            for (final clock in entry['reminderTimes'] as List)
              clock is Map ? clock['time'] : clock,
          ];
        }
      }
      if (value is Map<String, dynamic> &&
          TaskRepeatKind.validRuleShape(value, wire: true) &&
          TaskRepeatKind.supportsConfig(value)) {
        return value;
      }
    } on FormatException {
      throw const BackupException('重复规则损坏，未导入');
    }
    throw const BackupException('备份中有无法识别的重复规则，未导入');
  }

  Map<String, dynamic> _repeatConfig(Task task) {
    final config = task.repeatConfig.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(
            jsonDecode(jsonEncode(task.repeatConfig)) as Map,
          );
    config['enabled'] = true;
    config['type'] = task.repeatKind.wireValue;
    config['interval'] = task.repeatInterval;
    config['until'] = task.repeatUntil == null
        ? null
        : isoDate(task.repeatUntil!);
    final existing = config['instances'];
    final instances = existing is Map
        ? Map<String, dynamic>.from(jsonDecode(jsonEncode(existing)) as Map)
        : <String, dynamic>{};
    for (final date in instances.keys.toList(growable: false)) {
      final value = instances[date];
      if (value is! Map) continue;
      final entry = Map<String, dynamic>.from(value);
      // A false override reopens exactly one occurrence of a closed series.
      if (!task.completed || entry['completed'] != false) {
        entry.remove('completed');
      }
      if (entry.isEmpty) {
        instances.remove(date);
      } else {
        instances[date] = entry;
      }
    }
    for (final date in task.completedOccurrences) {
      final current = instances[date];
      instances[date] = {
        if (current is Map) ...Map<String, dynamic>.from(current),
        'completed': true,
      };
    }
    config['instances'] = instances;
    return config;
  }

  int? _parseWallTime(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  DateTime? _parseTime(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  DateTime? _parseTimeOrMillis(Object? value) {
    final parsed = _parseTime(value);
    if (parsed != null) return parsed;
    final millis = _intValue(value);
    if (millis == null || millis <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }

  int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}
