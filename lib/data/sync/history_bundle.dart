// Shared transport boundary for personal backups, HTTP and S3. Only portable
// facts and independently authorized text are encoded. Limit each compressed
// segment before allocation and validate every event before applying a page.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../../domain/services/local_date.dart';

const _fields = {
  'eventId',
  'operationId',
  'ordinal',
  'actorRef',
  'schema',
  'taskId',
  'kind',
  'itemId',
  'originalDate',
  'mutationId',
  'source',
  'committedAtUtc',
  'occurredAtUtc',
  'offsetMinutes',
  'localDay',
  'projectAfter',
  'projectBefore',
  'resultVersion',
  'text',
  'from',
  'to',
  'cause',
  'members',
  'observedComplete',
  'undoOf',
  'restoreFrom',
  'parents',
  'seriesGeneration',
  'itemGeneration',
  'coverage',
};
const _kinds = {
  'seriesBaseline',
  'resolve',
  'retention',
  'create',
  'title',
  'note',
  'url',
  'complete',
  'reopen',
  'cancel',
  'schedule',
  'deadline',
  'priority',
  'pinned',
  'project',
  'category',
  'column',
  'parent',
  'sort',
  'labels',
  'reminders',
  'repeat',
  'skip',
  'unskip',
  'trash',
  'restore',
  'itemAdd',
  'itemRemove',
  'itemTitle',
  'itemComplete',
  'itemReopen',
  'itemOrder',
  'projectCreate',
  'projectName',
  'archive',
  'unarchive',
  'projectComplete',
  'projectReopen',
};
void _require(bool value) {
  if (!value) throw const FormatException('历史数据无效');
}

bool _id(Object? x) =>
    x is String && x.isNotEmpty && x.length <= 512 && !x.contains('\u0000');
bool _timestamp(Object? x) => x is int && x.abs() <= 8640000000000000;

/// Versioned portable history. Text references point to immutable events.
class HistoryBundle {
  HistoryBundle({
    this.events = const [],
    this.texts = const [],
    this.redactions = const [],
  });
  final List<Map<String, dynamic>> events, texts, redactions;
  bool get isEmpty => events.isEmpty && texts.isEmpty && redactions.isEmpty;
  Map<String, Object?> toJson() => {
    'version': 1,
    'events': events,
    'texts': texts,
    'redactions': redactions,
  };

  /// Reject malformed or unknown fields before any transaction begins.
  static HistoryBundle parse(Object? value) {
    _require(value is Map && value['version'] == 1 && value.length == 4);
    final m = value as Map;
    List<Map<String, dynamic>> rows(String field) {
      final list = m[field];
      _require(list is List && list.length <= 500000);
      return [
        for (final r in list as List)
          if (r is Map<String, dynamic>)
            r
          else
            throw const FormatException('历史行无效'),
      ];
    }

    final result = HistoryBundle(
      events: rows('events'),
      texts: rows('texts'),
      redactions: rows('redactions'),
    );
    result.validate();
    return result;
  }

  void validate() {
    final ids = <String>{};
    for (final e in events) {
      if (e['kind'] == 'seriesBaseline') {
        final omitted = e['from'];
        final digest = RegExp(r'^baseline-[0-9a-f]{64}$');
        _require(
          _id(e['taskId']) &&
              e['text'] == null &&
              e['originalDate'] == null &&
              e['parents'] == null &&
              e['actorRef'] == 'unknown' &&
              e['source'] == 'unknown' &&
              e['seriesGeneration'] is String &&
              digest.hasMatch(e['seriesGeneration']) &&
              e['to'] is String &&
              digest.hasMatch(e['to']) &&
              omitted is List &&
              omitted.length <= 4 &&
              omitted.every(
                const {'enabled', 'interval', 'type', 'until'}.contains,
              ),
        );
      }
      _require(
        e['parents'] == null ||
            e['parents'] is List &&
                (e['parents'] as List).length <= 64 &&
                (e['parents'] as List).every(_id),
      );
      if (e['kind'] == 'retention') {
        _require(
          e['taskId'] == null &&
              e['text'] == null &&
              e['to'] is int &&
              const {0, 7, 30, 90}.contains(e['to']),
        );
      }
      _require(
        e.keys.every(_fields.contains) &&
            e['schema'] == 1 &&
            _kinds.contains(e['kind']) &&
            _id(e['eventId']) &&
            ids.add(e['eventId'] as String) &&
            _id(e['operationId']) &&
            _id(e['mutationId']) &&
            e['ordinal'] is int &&
            e['ordinal'] >= 0 &&
            e['ordinal'] < 1000000 &&
            _timestamp(e['committedAtUtc']) &&
            _timestamp(e['occurredAtUtc']) &&
            const {
              'manual',
              'assistant',
              'native',
              'notification',
              'widget',
              'cli',
              'unknown',
            }.contains(e['source']) &&
            const {'self', 'unknown'}.contains(e['actorRef']) &&
            (e['taskId'] != null || e['projectAfter'] != null) &&
            (e['originalDate'] == null ||
                e['originalDate'] is String &&
                    isValidIsoDate(e['originalDate'])) &&
            (e['text'] == null || e['text'] == true),
      );
      for (final key in [
        'taskId',
        'projectBefore',
        'projectAfter',
        'itemId',
        'undoOf',
        'restoreFrom',
        'cause',
      ]) {
        _require(e[key] == null || _id(e[key]));
      }
      if (const {
        'title',
        'note',
        'url',
        'labels',
        'itemTitle',
        'projectName',
      }.contains(e['kind'])) {
        _require(e['from'] == null && e['to'] == null);
      }
      _require(jsonEncode(e).length <= 65536);
    }
    ids.clear();
    for (final t in texts) {
      _require(
        t.keys.every(const {'id', 'before', 'after', 'expires'}.contains) &&
            _id(t['id']) &&
            ids.add(t['id'] as String) &&
            (t['expires'] == null || _timestamp(t['expires'])) &&
            (t['before'] == null || t['before'] is String) &&
            (t['after'] == null || t['after'] is String) &&
            (t['before'] != null || t['after'] != null),
      );
    }
    for (final r in redactions) {
      _require(
        r.length == 2 &&
            const {'text', 'task'}.contains(r['kind']) &&
            _id(r['target']),
      );
    }
  }

  /// Split encoded bytes, not code units. An emoji can cross a segment.
  List<String> pack() {
    final bytes = utf8.encode(jsonEncode(toJson()));
    _require(bytes.length <= maxTotal);
    return [
      for (int i = 0; i < bytes.length; i += partBytes)
        _encode(bytes.sublist(i, (i + partBytes).clamp(0, bytes.length))),
    ];
  }

  static const partBytes = 512 * 1024;
  static const maxTotal = 128 * 1024 * 1024;
  static String _encode(List<int> bytes) => jsonEncode({
    'digest': sha256.convert(bytes).toString(),
    'size': bytes.length,
    'body': base64Encode(gzip.encode(bytes)),
  });

  /// Validates the digest and bounds the output of the streaming inflater.
  static HistoryBundle unpack(Object? parts) {
    _require(
      parts is List &&
          parts.isNotEmpty &&
          parts.length <= maxTotal ~/ partBytes,
    );
    final out = BytesBuilder(copy: false);
    for (final part in parts as List) {
      _require(part is String && part.length <= partBytes * 2);
      final p = jsonDecode(part as String);
      _require(
        p is Map &&
            p.length == 3 &&
            p['body'] is String &&
            p['size'] is int &&
            p['size'] > 0 &&
            p['size'] <= partBytes,
      );
      final target = _BoundedBytes(p['size'] as int);
      final decoder = gzip.decoder.startChunkedConversion(target);
      decoder.add(base64Decode(p['body'] as String));
      decoder.close();
      final bytes = target.data.takeBytes();
      _require(
        bytes.length == p['size'] &&
            sha256.convert(bytes).toString() == p['digest'],
      );
      out.add(bytes);
    }
    return parse(jsonDecode(utf8.decode(out.takeBytes())));
  }
}

class _BoundedBytes implements Sink<List<int>> {
  _BoundedBytes(this.limit);
  final int limit;
  final data = BytesBuilder();
  @override
  void add(List<int> bytes) {
    _require(bytes.length + data.length <= limit);
    data.add(bytes);
  }

  @override
  void close() {}
}
