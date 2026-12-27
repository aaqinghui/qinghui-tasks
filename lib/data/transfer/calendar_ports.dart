// Adapters for consent-scoped calendar manifests and verified content.
// The HTTP server handles CAS with baseVersion. File transports only publish
// the current writer's manifest after the immutable body has been verified.
import 'dart:convert';
import '../sync/s3_codec.dart';
import '../sync/s3_wire.dart';
import '../sync/webdav_wire.dart';
import '../sync/qinghui_sync_client.dart';
import 'calendar_exchange.dart';

/// The index contains opaque IDs only; fetch a body after explicit selection.
class HttpCalendarPort implements CalendarPort {
  HttpCalendarPort(
    this.client,
    this.server,
    this.token,
    this.device,
    this.check,
  );
  final QinghuiSyncClient client;
  final String server, token, device;
  final void Function(String? id) check;
  final _responses = <String, Json>{};
  @override
  Future<List<String>> list() async {
    check(null);
    final r = await client.fileCalendarRequest(server, token, device);
    final ids = List<String>.from(r['ids']);
    if (ids.length > 256 || ids.any((id) => !s3Uuid.hasMatch(id))) {
      throw const FormatException('日历目录不完整');
    }
    return ids;
  }

  @override
  Future<List<Json>> heads(String id) async {
    check(id);
    final response = await client.fileCalendarRequest(
      server,
      token,
      device,
      id: id,
    );
    check(id);
    _responses[id] = response;
    return [if (response['version'] != 0) response['metadata'] as Json];
  }

  @override
  Future<String> body(String id, Json head) async {
    check(id);
    return _responses[id]!['content'] as String;
  }

  @override
  Future<void> write(String id, Json head, String content) async {
    check(id);
    await client.fileCalendarRequest(
      server,
      token,
      device,
      id: id,
      data: {
        'metadata': head,
        'content': content,
        'baseVersion': _responses[id]?['version'] ?? 0,
        'mutationId': s3Hash(canonical(head)),
      },
    );
  }
}

/// All paths below the caller's private root use a fixed, local vocabulary.
class FileCalendarPort implements CalendarPort {
  FileCalendarPort(this.wire, this.check);
  final Object wire;
  final void Function(String? id) check;
  String get _prefix =>
      '${(wire as S3Wire).config.key}.sync/file-calendars/v1/';
  Future<List<String>> _list(String? id) async {
    check(id);
    final keys = wire is S3Wire
        ? await (wire as S3Wire).calendarKeys(id, () => check(id))
        : await (wire as WebDavWire).calendarKeys(id, () => check(id));
    if (keys.length > (id == null ? 256 : 64) ||
        keys.any((k) => !s3Uuid.hasMatch(k))) {
      throw const FormatException('文件日历列表超限或不完整');
    }
    return keys;
  }

  @override
  Future<List<String>> list() => _list(null);
  Future<String?> _read(String id, String path) async {
    check(id);
    if (wire is S3Wire) return (wire as S3Wire).read('$_prefix$id/$path');
    return (wire as WebDavWire).readCalendar(id, path);
  }

  Future<void> _write(String id, String path, String text) async {
    check(id);
    if (wire is S3Wire) {
      await (wire as S3Wire).put('$_prefix$id/$path', text);
    } else {
      await (wire as WebDavWire).writeCalendar(id, path, text, () => check(id));
    }
    if (await _read(id, path) != text) {
      throw const FormatException('日历写入结果不明，稍后重新核对');
    }
  }

  @override
  Future<List<Json>> heads(String id) async {
    final result = <Json>[];
    for (final writer in await _list(id)) {
      final bytes = await _read(id, 'manifests/$writer.json');
      if (bytes == null || bytes.length > 65536) {
        throw const FormatException('日历索引不完整');
      }
      final decoded = jsonDecode(bytes) as Json;
      if (decoded['writer'] != writer ||
          decoded['id'] != id ||
          decoded['format'] != 'qinghui.calendar.v1') {
        throw const FormatException('日历索引与来源不符');
      }
      result.add(decoded);
    }
    return result;
  }

  @override
  Future<String> body(String id, Json head) async {
    final data = await _read(id, 'content/${head['digest']}.json');
    if (data == null) throw const FormatException('文件日历内容缺失');
    return (jsonDecode(data) as Map)['content'] as String;
  }

  @override
  Future<void> write(String id, Json head, String content) async {
    final writers = await _list(id);
    if (!writers.contains(head['writer']) && writers.length >= 64) {
      throw const FormatException('该日历写入设备已达上限');
    }
    if (writers.isEmpty) {
      final existing = await list();
      if (!existing.contains(id) && existing.length >= 256) {
        throw const FormatException('文件日历数量已达上限');
      }
    }
    if (!head['deleted']) {
      final path = 'content/${head["digest"]}.json';
      final prior = await _read(id, path);
      final data = jsonEncode({'content': content});
      if (prior == null) {
        await _write(id, path, data);
      } else if (prior != data) {
        throw const FormatException('日历内容与摘要不符');
      }
    }
    await _write(
      id,
      'manifests/${head["writer"]}.json',
      canonical({...head, 'format': 'qinghui.calendar.v1'}),
    );
  }
}
