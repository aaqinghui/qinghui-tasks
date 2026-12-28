// The wire and old backups may mix plain names and stable IDs.
// An override inherits the series project unless it explicitly moves.
// Never convert an empty override into a missing field: that would inherit tags.
import '../models/task.dart';

typedef TagResolver = String? Function(String projectId, String label);

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$');

/// Metadata can arrive later than a task. An unresolved UUID is not a name.
bool isTagReference(String value) => _uuid.hasMatch(value);

/// Null removes a label. Preserve the original collection on a no-op.
List<String> resolveTagList(
  List<String> values,
  String owner,
  TagResolver resolve,
) {
  List<String>? result;
  for (var i = 0; i < values.length; i++) {
    final next = resolve(owner, values[i]);
    if (next != values[i]) result ??= values.sublist(0, i);
    if (result != null && next != null) result.add(next);
  }
  return result?.toSet().toList() ?? values;
}

/// Rewrite both legacy names and explicit IDs without touching unrelated keys.
Map<String, dynamic> resolveInstanceTags(
  Map<String, dynamic> config,
  String owner,
  TagResolver resolve,
) {
  final raw = config['instances'];
  if (raw is! Map) return config;
  Map<String, dynamic>? edits;
  for (final entry in raw.entries) {
    final row = entry.value;
    if (row is! Map || entry.key is! String) continue;
    final moved = row['projectId'];
    final project = moved is String && moved.isNotEmpty ? moved : owner;
    Map<String, dynamic>? next;
    for (final key in const ['tagIds', 'tagNames']) {
      final values = row[key];
      if (values is! List || values.any((v) => v is! String)) continue;
      final before = values.cast<String>();
      final after = resolveTagList(before, project, resolve);
      if (!identical(before, after)) {
        (next ??= Map<String, dynamic>.from(row))[key] = after;
      }
    }
    if (next != null) {
      (edits ??= Map<String, dynamic>.from(raw))[entry.key as String] = next;
    }
  }
  return edits == null ? config : {...config, 'instances': edits};
}

/// Apply one scoped mapping to a complete task and its occurrence overrides.
Task resolveTaskTags(Task task, TagResolver resolve) {
  final labels = resolveTagList(task.labels, task.projectId, resolve);
  final repeat = resolveInstanceTags(
    task.repeatConfig,
    task.projectId,
    resolve,
  );
  if (identical(labels, task.labels) && identical(repeat, task.repeatConfig)) {
    return task;
  }
  return task.copyWith(labels: labels, repeatConfig: repeat);
}
