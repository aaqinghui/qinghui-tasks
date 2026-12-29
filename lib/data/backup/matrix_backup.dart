// Restore only identities the task import can preserve. Legacy task labels
// may be remapped by name, but rules can target records outside this backup.
// Ambiguous bindings require skipping the matrix group or resolving conflicts.
part of 'backup_service.dart';

Set<String> _matrixTagIds(MatrixRules? rules) {
  final ids = <String>{};
  void visit(Object? v) {
    if (v is List) {
      v.forEach(visit);
    }
    if (v is RuleJson) {
      if (v['type'] == 'tag') {
        for (final r in v['refs']) {
          ids.add(r['tagId']);
        }
      } else {
        v.values.forEach(visit);
      }
    }
  }

  visit(rules?.json);
  return ids;
}

extension _MatrixBackup on BackupService {
  MatrixRules _matrixImport(
    BackupDecodeResult src,
    Map<String, String> tagIds,
    bool duplicate,
  ) {
    final incoming = src.matrix!;
    final snapshot = _repository.matrix.read();
    if (snapshot.readOnly) throw const BackupException('本地矩阵数据无法读取，请取消导入矩阵方案');
    final projects = {
      for (final v in _repository.listProjects(includeArchived: true)) v.id: v,
    };
    final tags = {
      for (final v in _repository.listTags(includeDeleted: true)) v.id: v,
    };
    final cats = {
      for (final v in _repository.listCategories(includeDeleted: true)) v.id: v,
    };
    final originals = {for (final v in src.metadata.projects) v.id: v};
    final labels = {for (final v in src.metadata.tags) v.id: v};
    final groups = {for (final v in src.metadata.categories) v.id: v};
    Never conflict() =>
        throw const BackupException('矩阵方案关联的标签、分类或清单与本机不一致，请取消导入矩阵方案或先处理冲突');
    void project(String id) {
      if (id == 'inbox') return;
      final local = projects[id], prior = originals[id];
      if (local != null &&
          (prior == null ||
              prior.name != local.name ||
              prior.archived != local.archived)) {
        conflict();
      }
    }

    void inspect(Object? value) {
      if (value is List) {
        for (final item in value) {
          inspect(item);
        }
        return;
      }
      if (value is! RuleJson) return;
      switch (value['type']) {
        case 'tag':
          for (final r in value['refs']) {
            final id = r['tagId'];
            final owner = r['projectId'];
            project(owner);
            final source = labels[id], other = tags[id];
            // Preserve the inactive ID, never reattach the tombstone by name.
            if (other != null &&
                other.deleted &&
                other.projectId == owner &&
                (source == null || source.projectId == owner)) {
              continue;
            }
            if (tagIds[id] != null && tagIds[id] != id ||
                source != null && source.projectId != owner ||
                other != null &&
                    (source == null ||
                        other.projectId != owner ||
                        source.name != other.name ||
                        source.deleted != other.deleted)) {
              conflict();
            }
          }
        case 'category':
          for (final id in value['ids']) {
            final local = cats[id], other = groups[id];
            if (local != null &&
                (other == null ||
                    local.name != other.name ||
                    local.deleted != other.deleted)) {
              conflict();
            }
          }
        case 'project':
          for (final id in value['ids']) {
            project(id);
          }
        default:
          for (final entry in value.values) {
            inspect(entry);
          }
      }
    }

    inspect(incoming.json);
    if (!snapshot.exists) return incoming;
    var result = snapshot.rules;
    try {
      for (final p in incoming.profiles) {
        final identical = result.profiles
            .where((v) => v['id'] == p['id'])
            .firstOrNull;
        if (identical != null &&
            matrixCanonical(identical) == matrixCanonical(p)) {
          continue;
        }
        final name = result.suggest(p['name']);
        if (identical != null || name != p['name']) {
          if (!duplicate) continue;
          final id = const Uuid().v5(
            'd8ff16dd-97b4-457a-94de-0582abf3f870',
            matrixCanonical(p),
          );
          if (result.profiles.any((e) => e['id'] == id)) continue;
          p['id'] = id;
          p['name'] = name;
        }
        result = result.upsert(p, activate: false);
      }
      return result;
    } on FormatException catch (e) {
      throw BackupException(e.message);
    }
  }
}
