// Transport validation runs before a cursor or any task in the page is applied.
// Unknown but well-formed rule types stay available for a later repair page.
// Invalid shapes must not clear existing data through enum fallback.
import '../../domain/models/task.dart';

int? _wireInteger(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite && value == value.truncate()) {
    return value.toInt();
  }
  return null;
}

/// Accept only a complete, ordered task stream before committing its cursor.
/// Mirrors the shared Android/HarmonyOS contract in behavior-vectors.json.
bool validPullPage({
  required int since,
  required int end,
  required bool hasMore,
  required List<int> revisions,
}) {
  if (end < since) return false;
  if (hasMore && revisions.isEmpty) return false;
  if (revisions.length > 200) return false;
  var previous = since;
  for (final revision in revisions) {
    if (revision <= previous || revision > end) return false;
    previous = revision;
  }
  return true;
}

bool validTaskPullPage(Object? rawPage, int since) {
  if (rawPage is! Map) return false;
  final end = _wireInteger(rawPage['revision']);
  final more = rawPage['hasMore'];
  final changes = rawPage['changes'];
  if (end == null || more is! bool || changes is! List) return false;
  final revisions = <int>[];
  for (final rawChange in changes) {
    if (rawChange is! Map) return false;
    final entity = rawChange['entity'];
    final id = rawChange['entityId'];
    final operation = rawChange['operation'];
    if (entity is! Map || id is! String || id.trim().isEmpty) return false;
    if (!TaskRepeatKind.validRuleShape(entity['repeat'], wire: true)) {
      return false;
    }
    final deleted = operation == 'delete';
    if (rawChange['entityType'] != 'task') return false;
    if (!deleted && operation != 'upsert') return false;
    if ((!deleted || entity.containsKey('id')) && entity['id'] != id) {
      return false;
    }
    if (!deleted) {
      final title = entity['title'];
      if (title is! String || title.trim().isEmpty) return false;
    }
    final version = _wireInteger(entity['version']);
    if (version == null || version <= 0) return false;
    final revision = _wireInteger(rawChange['revision']);
    if (revision == null) return false;
    revisions.add(revision);
  }
  return validPullPage(
    since: since,
    end: end,
    hasMore: more,
    revisions: revisions,
  );
}
