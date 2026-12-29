// Incremental slots keep the existing business codec and version vectors.
// A change set publishes only changed entity / history rows. A checkpoint
// carries the complete writer contribution, including atomic group evidence.
import 'dart:convert';
import 'dart:math' as math;

import 's3_codec.dart';
import 's3_wire.dart';

const deltaInvalid = S3Error('增量记录缺失、分叉或损坏，已停止写入，请核对同步位置');
const deltaLimit = S3Error('增量记录达到安全上限，请先导出并换用新位置');

void requireDelta(bool ok) {
  if (!ok) throw deltaInvalid;
}

Json _compact(Json e) {
  final Json payload = e['payload'];
  if (e['kind'] != 'task' || payload['purgedAt'] == null) return e;
  return {
    ...e,
    'payload': {
      'id': payload['id'],
      'purgedAt': payload['purgedAt'],
      'deletedAt': payload['deletedAt'],
    },
  };
}

Json _expand(Json e) {
  final Json p = e['payload'];
  if (e['kind'] != 'task' || p['purgedAt'] == null) return e;
  requireDelta(
    p.length == 3 && p['id'] == e['id'] && p.containsKey('deletedAt'),
  );
  return {...e, 'payload': deltaTerminal(p)};
}

String deltaKey(Json e) => jsonEncode([e['kind'], e['id']]);

// Disk ordering and canonical map ordering need not match. A receiver never
// republishes history merely because it sorted IDs instead of timestamps.
void sortDeltaFacts(List<Json> events, List<Json> redactions) {
  events.sort((a, b) => (a['eventId'] as String).compareTo(b['eventId']));
  redactions.sort((a, b) => canonical(a).compareTo(canonical(b)));
}

/// Independent history rows prevent a title edit from uploading the event log.
class DeltaRows {
  DeltaRows(this.meta, this.rows, this.groups);
  final Json meta;
  final Map<String, Json> rows;
  final List<List<String>> groups;

  factory DeltaRows.split(Json slot) {
    final meta = Json.of(slot)..remove('sourceFingerprint');
    final entities = meta.remove('entities') as List;
    final history = Json.of(meta.remove('history') as Json);
    final facts = history.remove('inline') as Json;
    requireDelta(facts['version'] == 1 && (facts['texts'] as List).isEmpty);
    meta['history'] = history;
    return DeltaRows(meta, {
      for (final Json e in entities) deltaKey(e): _compact(e),
      for (final Json e in facts['events']) 'e:${e['eventId']}': e,
      for (final Json e in facts['redactions']) 'r:${canonical(e)}': e,
    }, []);
  }

  Json materialize(String source) {
    final items = <Json>[], events = <Json>[], redactions = <Json>[];
    for (final e in rows.entries) {
      if (e.key.startsWith('e:')) {
        requireDelta(e.key == 'e:${e.value['eventId']}');
        events.add(e.value);
      } else if (e.key.startsWith('r:')) {
        requireDelta(e.key == 'r:${canonical(e.value)}');
        redactions.add(e.value);
      } else {
        requireDelta(e.key == deltaKey(e.value));
        items.add(_expand(e.value));
      }
    }
    sortDeltaFacts(events, redactions);
    items.sort((a, b) {
      final order = (a['kind'] as String).compareTo(b['kind']);
      return order != 0 ? order : (a['id'] as String).compareTo(b['id']);
    });
    return {
      ...meta,
      'sourceFingerprint': source,
      'entities': items,
      'history': {
        ...meta['history'] as Json,
        'inline': {
          'version': 1,
          'events': events,
          'texts': <Json>[],
          'redactions': redactions,
        },
      },
    };
  }

  Json diff(
    DeltaRows? old,
    bool checkpoint,
    Iterable<List<String>> intents,
    int seq,
  ) {
    final previous = old?.rows ?? {};
    final changed = <String, Json>{
      for (final e in rows.entries)
        if (!previous.containsKey(e.key) ||
            canonical(previous[e.key]) != canonical(e.value))
          e.key: e.value,
    };
    final members = changed.keys.where((k) => k.startsWith('[')).toList()
      ..sort();
    // Different user transactions may share a network request. Preserve their
    // distinct atomic membership across checkpoint boundaries.
    if (old != null) groups.addAll(old.groups);
    final keys = members.toSet();
    final fresh = <List<String>>[];
    for (final intent in intents) {
      final group = intent.where(keys.contains).toList();
      if (group.length > 1) {
        fresh.add([
          '$seq',
          for (final k in group)
            canonical([k, rows[k]!['digest'], rows[k]!['vector']]),
        ]);
      }
    }
    groups.addAll(fresh);
    final data = <String, dynamic>{
      'meta': meta,
      'set': checkpoint ? rows : changed,
      'remove': checkpoint
          ? <String>[]
          : previous.keys.where((k) => !rows.containsKey(k)).toList(),
      'groups': checkpoint ? groups : fresh,
    };
    return data;
  }

  static DeltaRows apply(DeltaRows? old, Json data, bool checkpoint) {
    requireDelta(data.length == 4 && (checkpoint || old != null));
    final next = checkpoint
        ? <String, Json>{}
        : Map<String, Json>.of(old!.rows);
    final groups = checkpoint
        ? <List<String>>[]
        : List<List<String>>.of(old!.groups);
    for (final String k in data['remove']) {
      requireDelta(
        !checkpoint && next.remove(k) != null && !data['set'].containsKey(k),
      );
    }
    for (final e in (data['set'] as Json).entries) {
      next[e.key] = e.value as Json;
    }
    for (final raw in data['groups']) {
      final keys = List<String>.from(raw);
      requireDelta(
        keys.length > 2 &&
            (int.tryParse(keys.first) ?? 0) > 0 &&
            keys.toSet().length == keys.length,
      );
      groups.add(keys);
    }
    return DeltaRows(data['meta'], next, groups);
  }
}

/// Split encoded bytes without ever decoding a partial UTF-8 character.
List<String> deltaParts(Json data) {
  final bytes = utf8.encode(canonical(data));
  const size = 1024 * 1024;
  if (bytes.length > 512 * size) throw deltaLimit;
  return [
    for (int i = 0; i < bytes.length; i += size)
      base64Encode(bytes.sublist(i, math.min(i + size, bytes.length))),
  ];
}
