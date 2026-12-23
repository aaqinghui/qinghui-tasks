// Maps GET /v1/external-calendars to the safe subset used by the local cache.
// Server responses may contain private URLs and usernames. Persist only the
// child identifiers, display names and switches from server/internal/httpapi/external.go.
import 'dart:convert';

import '../../domain/models/external_event.dart';
import 'sync_protocol.dart';

const _invalid = SyncApiException('订阅列表格式异常，请稍后重新刷新');

List<T> _rows<T>(Object? values, T Function(String, Map) parse) {
  if (values is! List) throw _invalid;
  final ids = <String>{};
  return values
      .map((value) {
        if (value is! Map) throw _invalid;
        final id = value['id'];
        if (id is! String || id.trim().isEmpty || !ids.add(id)) throw _invalid;
        if (value['enabled'] != null && value['enabled'] is! bool) {
          throw _invalid;
        }
        return parse(id, value);
      })
      .toList(growable: false);
}

String _text(Object? value, String fallback) {
  if (value == null) return fallback;
  if (value is! String) throw _invalid;
  return value.trim().isEmpty ? fallback : value;
}

List<ExternalCalendarSource> _children(Object? raw) => _rows(
  raw,
  (id, row) => ExternalCalendarSource(
    id: id,
    name: _text(row['name'], '未命名日历'),
    enabled: row['enabled'] != false,
  ),
);

/// Rejects malformed snapshots before they can overwrite a usable cache.
/// Older servers may omit calendars, but the parent list must be present.
List<ExternalCalendarSubscription> parseExternalSubscriptions(Object? values) =>
    _rows(
      values,
      (id, row) => ExternalCalendarSubscription(
        id: id,
        kind: _text(row['kind'], 'ics'),
        name: _text(row['name'], '外部日历'),
        color: _text(row['color'], '#7B6DD8'),
        enabled: row['enabled'] != false,
        syncFailed: row['status'] == 'error',
        hasCalendarList: row.containsKey('calendars'),
        calendars: row.containsKey('calendars')
            ? _children(row['calendars'])
            : const [],
      ),
    );

/// Encodes only allowlisted child metadata, never the original server object.
String encodeCalendarSources(List<ExternalCalendarSource> sources) =>
    jsonEncode([
      for (final source in sources)
        {'id': source.id, 'name': source.name, 'enabled': source.enabled},
    ]);

/// A damaged child payload must not prevent startup or hide the parent.
List<ExternalCalendarSource> decodeCalendarSources(String raw) {
  try {
    return _children(jsonDecode(raw));
  } on FormatException {
    return const [];
  } on SyncApiException {
    return const [];
  }
}
