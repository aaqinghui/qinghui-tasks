// Project, category, tag and saved-filter tool writes.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'agent_tool_executor.dart';

extension _AgentToolOrganizerWrites on AgentToolExecutor {
  Map<String, Object?> _projectCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    if (_optionalString(args['icon'], 'icon') != null) {
      throw const AgentToolException('UNSUPPORTED_FIELD', '暂不支持清单图标');
    }
    final project = _repository.createProject(
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
    );
    return {'project': _projectJson(project), 'projectId': project.id};
  }

  Map<String, Object?> _projectUpdate(Map<String, dynamic> args) {
    final projectId = _requiredString(args['projectId'], 'projectId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color', 'icon', 'archived'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    if (patch.containsKey('icon') &&
        _optionalString(patch['icon'], 'icon') != null) {
      throw const AgentToolException('UNSUPPORTED_FIELD', '暂不支持清单图标');
    }
    final current = _repository
        .listProjects(includeArchived: true)
        .where((project) => project.id == projectId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('PROJECT_NOT_FOUND', '清单不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    final nextArchived = patch.containsKey('archived')
        ? _requiredBool(patch['archived'], 'archived')
        : current.archived;
    if (nextName == current.name &&
        nextColor == current.color &&
        nextArchived == current.archived) {
      return {'project': _projectJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '清单已变化，请刷新后重试');
    }
    final saved = _repository.updateProject(
      id: projectId,
      name: patch.containsKey('name') ? nextName : null,
      color: patch.containsKey('color') ? nextColor : null,
      archived: patch.containsKey('archived') ? nextArchived : null,
    );
    return {'project': _projectJson(saved)};
  }

  Map<String, Object?> _categoryCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final category = _repository.createCategory(
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
      icon: _optionalString(args['icon']) ?? '📌',
    );
    return {'category': _categoryJson(category), 'categoryId': category.id};
  }

  Map<String, Object?> _categoryUpdate(Map<String, dynamic> args) {
    final categoryId = _requiredString(args['categoryId'], 'categoryId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color', 'icon'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listCategories()
        .where((category) => category.id == categoryId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('CATEGORY_NOT_FOUND', '分类不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    final nextIcon = patch.containsKey('icon')
        ? (_optionalString(patch['icon'], 'icon') ?? '')
        : current.icon;
    if (nextName == current.name &&
        nextColor == current.color &&
        nextIcon == current.icon) {
      return {'category': _categoryJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '分类已变化，请刷新后重试');
    }
    final saved = _repository.updateCategory(
      categoryId,
      name: patch.containsKey('name') ? nextName : null,
      color: patch.containsKey('color') ? nextColor : null,
      icon: patch.containsKey('icon') ? nextIcon : null,
    );
    return {'category': _categoryJson(saved)};
  }

  Map<String, Object?> _categoryDelete(Map<String, dynamic> args) {
    final categoryId = _requiredString(args['categoryId'], 'categoryId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listCategories()
        .where((category) => category.id == categoryId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('CATEGORY_NOT_FOUND', '分类不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '分类已变化，请刷新后重试');
    }
    final saved = _repository.deleteCategory(categoryId);
    return {
      'categoryId': categoryId,
      'deleted': true,
      'version': saved.version,
    };
  }

  Map<String, Object?> _tagCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final projectId = _requiredString(args['projectId'], 'projectId');
    _requireProject(projectId);
    final tag = _repository.saveTag(
      projectId: projectId,
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
    );
    return {'tag': _tagJson(tag), 'tagId': tag.id};
  }

  Map<String, Object?> _tagUpdate(Map<String, dynamic> args) {
    final tagId = _requiredString(args['tagId'], 'tagId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listTags()
        .where((tag) => tag.id == tagId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '标签不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    if (nextName == current.name && nextColor == current.color) {
      return {'tag': _tagJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '标签已变化，请刷新后重试');
    }
    final saved = _repository.saveTag(
      id: tagId,
      projectId: current.projectId,
      name: nextName,
      color: nextColor,
    );
    return {'tag': _tagJson(saved)};
  }

  Map<String, Object?> _tagDelete(Map<String, dynamic> args) {
    final tagId = _requiredString(args['tagId'], 'tagId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listTags()
        .where((tag) => tag.id == tagId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '标签不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '标签已变化，请刷新后重试');
    }
    final deleted = _repository.deleteTag(tagId);
    for (final task in [
      ..._repository.listActive(),
      ..._repository.listTrash(),
    ]) {
      if (!task.labels.contains(tagId) && !task.labels.contains(current.name)) {
        continue;
      }
      _repository.saveTask(
        task.copyWith(
          labels: task.labels
              .where((label) => label != tagId && label != current.name)
              .toList(growable: false),
          updatedAt: _clock().toUtc(),
        ),
      );
    }
    return {'tagId': tagId, 'deleted': true, 'version': deleted.version};
  }

  Map<String, Object?> _filterCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final criteria = TaskFilterCriteria.fromJson(
      _requiredMap(args['criteria'], 'criteria'),
    );
    final filter = _repository.saveSavedFilter(
      name: _requiredString(args['name'], 'name'),
      criteria: criteria,
    );
    return {'filter': _filterJson(filter), 'filterId': filter.id};
  }

  Map<String, Object?> _filterUpdate(Map<String, dynamic> args) {
    final filterId = _requiredString(args['filterId'], 'filterId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'criteria'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listSavedFilters()
        .where((filter) => filter.id == filterId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '筛选器不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final rawCriteria = patch['criteria'];
    if (patch.containsKey('criteria') && rawCriteria is! Map) {
      throw const AgentToolException('INVALID_ARGUMENT', 'criteria 必须是对象');
    }
    final nextCriteria = patch.containsKey('criteria')
        ? TaskFilterCriteria.fromJson(
            Map<String, dynamic>.from(rawCriteria as Map),
          )
        : current.criteria;
    if (nextName == current.name &&
        jsonEncode(nextCriteria.toJson()) ==
            jsonEncode(current.criteria.toJson())) {
      return {'filter': _filterJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '筛选器已变化，请刷新后重试');
    }
    final saved = _repository.saveSavedFilter(
      id: filterId,
      name: nextName,
      criteria: nextCriteria,
    );
    return {'filter': _filterJson(saved)};
  }

  Map<String, Object?> _filterDelete(Map<String, dynamic> args) {
    final filterId = _requiredString(args['filterId'], 'filterId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listSavedFilters()
        .where((filter) => filter.id == filterId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '筛选器不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '筛选器已变化，请刷新后重试');
    }
    final deleted = _repository.deleteSavedFilter(filterId);
    return {'filterId': filterId, 'deleted': true, 'version': deleted.version};
  }
}
