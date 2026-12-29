// RFC 4918 transport for private device slots. Authentication is only added
// to locally constructed HTTPS URLs. A partial listing is never a deletion.
// File safety, retry and capacity rules: docs/WEBDAV_SYNC_IMPLEMENTATION.md §3.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../database/sync_ledger.dart';
import 'file_store.dart';
import 's3_wire.dart';
import 'webdav_config.dart';
import 'webdav_listing.dart';

const _props =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getetag/>'
    '<d:getcontentlength/></d:prop></d:propfind>';
const _changed = S3Error('网盘内容已变化，请重新核对后同步');
const _absent = S3Error('已使用的同步位置或设备文件缺失，请检查目录或恢复文件');
const _tooLarge = S3Error('同步目录超过容量限制，已暂停写入，请检查同步设备或导出备份');

class DavError extends S3Error {
  const DavError(this.code, super.message);
  final int code;
}

typedef _Response = ({int status, String body, String? etag});
typedef _Size = ({int bytes, int count, String hash});

/// One round per instance; a profile change always creates a new client.
class WebDavWire implements DirectoryStore, DeltaWire {
  WebDavWire(
    this.config,
    String password, {
    http.Client? client,
    this.ledger,
    this.recovery = false,
  }) : _http = client ?? http.Client(),
       _auth =
           'Basic ${base64Encode(utf8.encode('${config.username}:$password'))}' {
    if (password.isEmpty) throw const S3Error('请输入 WebDAV 密码或应用密码');
    config.checkKeyLength();
  }

  final WebDavConfig config;
  final SyncLedger? ledger;
  final http.Client _http;
  final String _auth;
  final bool recovery;
  final _files = <String, DavEntry>{};
  final _sizes = <String, _Size>{};
  final _observed = <String, String?>{};
  void Function()? _guard;
  bool _fresh = false;
  String? _written;
  int? _missingFrom;
  @override
  bool get missing => _missingFrom != null;
  @override
  String? get verifiedListing {
    if (recovery ||
        missing ||
        _files.isEmpty ||
        _files.values.any((v) => v.tag == null)) {
      return null;
    }
    final sorted = _files.keys.toList()..sort();
    return s3Hash(
      jsonEncode([
        for (final key in sorted) [key, _files[key]!.tag, _files[key]!.length],
      ]),
    );
  }

  @override
  void setGuard(void Function() guard) => _guard = guard;
  @override
  void bypassCache() => _fresh = true;
  @override
  void close() => _http.close();
  String get _source => config.source;
  List<String> get _path => config.devices;
  // Immutable history objects are siblings of devices/. They never enter
  // slot discovery, conditional slot cache, or the directory-size witness.
  static final _historyFile = RegExp(
    r'^history-([0-9a-f-]{36})-(?:index-)?([0-9a-f]{64})\.json$',
  );
  bool _probedDelete = false;

  // Private group objects never share the task listing, validators or cached bodies.
  final _missingGroupKeys = <String>{};
  final _groupTags = <String, String?>{};
  List<String> _groupRoot(String path) {
    if (!const [
      'habits/v1/core',
      'habits/v1/journal',
      'habits/v1/preferences',
      'preferences/v1/profile',
      'preferences/navigation/v1',
      'matrix-rules/v1',
    ].contains(path)) {
      throw invalidListing;
    }
    return [...config.root, 'sync', ...path.split('/')];
  }

  Future<List<String>> groupListing(String path, void Function() guard) async {
    guard();
    final rows = await _find([..._groupRoot(path), 'devices'], children: true);
    if (rows == null) return [];
    if (rows.length > (path == 'preferences/v1/profile' ? 512 : 64)) {
      throw _tooLarge;
    }
    return [
      for (final e in rows.entries)
        if (e.key.endsWith('.json') &&
            s3Uuid.hasMatch(e.key.substring(0, e.key.length - 5)) &&
            !e.value.folder)
          'devices/${e.key}'
        else
          throw invalidListing,
    ];
  }

  Future<String?> readGroup(
    String path,
    String key,
    void Function() guard,
  ) async {
    guard();
    final url = config.uri([..._groupRoot(path), ...key.split('/')]);
    final r = await _request(
      'GET',
      url,
      headers: {'Cache-Control': 'no-cache'},
    );
    _groupTags[url.toString()] = r.etag;
    if (r.status == 404) {
      _missingGroupKeys.add(url.toString());
      return null;
    }
    _missingGroupKeys.remove(url.toString());
    if (r.status != 200 || r.body.isEmpty) throw _changed;
    return r.body;
  }

  Future<void> writeGroup(
    String path,
    String key,
    String body,
    void Function() guard,
  ) async {
    final folder = [..._groupRoot(path), ...key.split('/')];
    folder.removeLast();
    for (var n = config.root.length + 1; n <= folder.length; n++) {
      guard();
      final dir = folder.take(n).toList();
      if (await _find(dir) != null) continue;
      guard();
      final mk = await _request('MKCOL', config.uri(dir, folder: true));
      if (mk.status != 201 && (mk.status != 405 || await _find(dir) == null)) {
        throw _changed;
      }
    }
    final url = config.uri([..._groupRoot(path), ...key.split('/')]);
    final tag = _groupTags[url.toString()];
    guard();
    final r = await _request(
      'PUT',
      url,
      body: body,
      headers: {
        'If-Match': ?tag,
        if (_missingGroupKeys.contains(url.toString())) 'If-None-Match': '*',
      },
    );
    if (!const {200, 201, 204}.contains(r.status)) throw pendingUpload;
  }

  Uri _file(String key) {
    final history = _historyFile.firstMatch(key);
    if (history != null && s3Uuid.hasMatch(history.group(1)!)) {
      return config.uri([...config.root, 'sync', key]);
    }
    if (!key.endsWith('.json') ||
        !s3Uuid.hasMatch(key.substring(0, key.length - 5))) {
      throw invalidListing;
    }
    return config.uri([..._path, key]);
  }

  Future<_Response> _request(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    _guard?.call();
    config.checkTarget(url);
    if (url.origin != config.base.origin ||
        url.scheme != 'https' ||
        url.userInfo.isNotEmpty) {
      throw invalidListing;
    }
    final until = int.tryParse(ledger?.get(_source, 'cooldown') ?? '') ?? 0;
    final wait = until - DateTime.now().millisecondsSinceEpoch;
    if (wait > 0) throw DavError(429, '请求过于频繁，请在 ${(wait / 1000).ceil()} 秒后重试');
    final req = http.Request(method, url)..followRedirects = false;
    req.headers.addAll({'Authorization': _auth, ...headers});
    if (body != null) {
      req.headers['Content-Type'] = method == 'PUT'
          ? 'application/json; charset=utf-8'
          : 'application/xml; charset=utf-8';
      req.bodyBytes = utf8.encode(body);
    }
    try {
      final result = await _send(req).timeout(const Duration(seconds: 60));
      _guard?.call();
      return result;
    } on S3Error catch (e) {
      // A 5xx, truncated response or intermediary failure does not prove
      // that a server never committed the original PUT.
      if (method == 'PUT' &&
          (e is! DavError || e.code >= 500 && e.code != 507)) {
        throw pendingUpload;
      }
      rethrow;
    } on SyncScopeException {
      rethrow;
    } on HandshakeException {
      throw const S3Error('证书验证失败，请检查 WebDAV 主机名和证书');
    } catch (_) {
      close();
      throw method == 'PUT'
          ? pendingUpload
          : const S3Error('无法连接 WebDAV，请检查网络和地址');
    }
  }

  Future<_Response> _send(http.Request req) async {
    final r = await _http.send(req);
    final status = r.statusCode;
    final headers = {
      for (final h in r.headers.entries) h.key.toLowerCase(): h.value,
    };
    final limit = status == 207
        ? 2 * 1024 * 1024
        : status == 200 && req.method == 'GET'
        ? S3Wire.maxBytes
        : 65536;
    if ((r.contentLength ?? 0) > limit) throw _tooLarge;
    final data = BytesBuilder(copy: false);
    await for (final chunk in r.stream) {
      if (chunk.length + data.length > limit) throw _tooLarge;
      data.add(chunk);
    }
    if (status == 423 || status == 429 || status == 503) {
      final now = DateTime.now();
      final header = headers['retry-after'] ?? '';
      int? seconds = int.tryParse(header);
      if (seconds == null && header.isNotEmpty) {
        try {
          seconds = HttpDate.parse(header).difference(now).inSeconds + 1;
        } catch (_) {}
      }
      final n = (int.tryParse(ledger?.get(_source, 'backoff') ?? '0') ?? 0)
          .clamp(0, 4);
      final delay = seconds != null && seconds > 0
          ? seconds.clamp(1, 86400 * 30)
          : ((60 << n).clamp(60, 900) + now.millisecond % 11);
      ledger?.put(_source, 'backoff', '${n + 1}');
      ledger?.put(
        _source,
        'cooldown',
        '${now.millisecondsSinceEpoch + delay * 1000}',
      );
      throw DavError(status, '网盘繁忙或文件被锁定，请在 $delay 秒后重试');
    }
    if (status >= 300 &&
        status != 304 &&
        status != 404 &&
        !(req.method == 'MKCOL' && status == 405)) {
      if (req.method == 'DELETE' && const {403, 405, 501}.contains(status)) {
        throw const FileDeleteUnavailable('网盘不允许安全删除历史分块');
      }
      throw DavError(status, switch (status) {
        401 => '请检查用户名和应用密码',
        403 =>
          req.method == 'GET' || req.method == 'PROPFIND'
              ? '没有读取权限，请检查 WebDAV 目录'
              : '没有写入权限，请检查网盘设置',
        409 => '父目录不存在，请核对 WebDAV 路径',
        412 => '网盘文件已更新，请重新同步',
        413 || 507 => '快照过大或网盘空间不足，请检查容量',
        >= 300 && < 400 => '地址发生重定向，请填写最终的 WebDAV 地址',
        _ => '网盘请求失败（HTTP $status），请检查 WebDAV 服务',
      });
    }
    final text = status == 200 && req.method == 'GET' || status == 207
        ? utf8.decode(data.takeBytes())
        : '';
    return (status: status, body: text, etag: strongTag(headers['etag']));
  }

  Future<Map<String, DavEntry>?> _find(
    List<String> path, {
    bool children = false,
  }) async {
    final uri = config.uri(path, folder: true);
    final r = await _request(
      'PROPFIND',
      uri,
      headers: {'Depth': children ? '1' : '0'},
      body: _props,
    );
    if (r.status == 404) return null;
    if (r.status != 207) throw invalidListing;
    return parseDavListing(r.body, uri, children: children);
  }

  List<String> _deltaPath(String path) => [
    ...config.root,
    'sync',
    'delta',
    'v1',
    ...deltaSegments(path),
  ];
  final _created = <String>{};
  @override
  Future<List<String>> deltaNames(String folder) async {
    final entries = await _find(_deltaPath(folder), children: true);
    if (entries == null) return [];
    if (entries.length > 128 || entries.values.any((item) => item.folder)) {
      throw invalidListing;
    }
    return entries.keys.toList()..sort();
  }

  @override
  Future<String?> deltaRead(String path) async {
    final r = await _request(
      'GET',
      config.uri(_deltaPath(path)),
      headers: {'Cache-Control': 'no-cache'},
    );
    if (r.status == 404) return null;
    if (r.status != 200 || r.body.isEmpty) throw _changed;
    return r.body;
  }

  @override
  Future<void> deltaWrite(
    String path,
    String body,
    void Function() guard,
  ) async {
    final parts = _deltaPath(path);
    for (var i = 1; i < parts.length; i++) {
      final dir = parts.take(i).toList();
      final uri = config.uri(dir, folder: true);
      if (_created.contains(uri.toString())) continue;
      guard();
      if (await _find(dir) == null) {
        guard();
        final r = await _request('MKCOL', uri);
        if (r.status != 201 && (r.status != 405 || await _find(dir) == null)) {
          throw _changed;
        }
      }
      _created.add(uri.toString());
    }
    guard();
    final r = await _request(
      'PUT',
      config.uri(parts),
      body: body,
      headers: {'If-None-Match': '*'},
    );
    if (!const {200, 201, 204}.contains(r.status)) throw pendingUpload;
  }

  List<String> get _calendarRoot => [
    ...config.root,
    'sync',
    'file-calendars',
    'v1',
  ];
  final _calendarTags = <String, String?>{};
  Future<List<String>> calendarKeys(String? id, void Function() guard) async {
    guard();
    if (id != null && !s3Uuid.hasMatch(id)) throw invalidListing;
    final path = [
      ..._calendarRoot,
      if (id != null) ...[id, 'manifests'],
    ];
    final entries = await _find(path, children: true);
    if (entries == null) return [];
    final result = <String>[];
    for (final row in entries.entries) {
      if (row.value.folder != (id == null)) throw invalidListing;
      final name = row.key;
      final key = id == null
          ? name
          : name.endsWith('.json')
          ? name.substring(0, name.length - 5)
          : '';
      if (!s3Uuid.hasMatch(key)) throw invalidListing;
      result.add(key);
    }
    return result;
  }

  List<String> _calendarPath(String id, String path) {
    if (!s3Uuid.hasMatch(id) ||
        !RegExp(
          r'^(manifests/[0-9a-f-]{36}|content/[a-f0-9]{64})\.json$',
        ).hasMatch(path)) {
      throw invalidListing;
    }
    return [..._calendarRoot, id, ...path.split('/')];
  }

  Future<String?> readCalendar(String id, String path) async {
    final uri = config.uri(_calendarPath(id, path));
    final r = await _request('GET', uri);
    if (r.status == 404) return null;
    if (r.status != 200 || r.etag == null) throw invalidListing;
    _calendarTags['$id/$path'] = r.etag;
    return r.body;
  }

  Future<void> writeCalendar(
    String id,
    String path,
    String data,
    void Function() guard,
  ) async {
    final parts = _calendarPath(id, path);
    for (var i = config.root.length + 1; i < parts.length; i++) {
      guard();
      final folder = parts.sublist(0, i);
      if (await _find(folder) != null) continue;
      guard();
      final create = await _request('MKCOL', config.uri(folder, folder: true));
      if (create.status != 201 && create.status != 405) throw invalidListing;
    }
    guard();
    final etag = _calendarTags['$id/$path'];
    final r = await _request(
      'PUT',
      config.uri(parts),
      body: data,
      headers: etag == null ? {'If-None-Match': '*'} : {'If-Match': etag},
    );
    if (!const {200, 201, 204}.contains(r.status)) throw invalidListing;
  }

  Future<Map<String, DavEntry>> _scan() async {
    final all = await _find(_path, children: true);
    _missingFrom = null;
    if (all == null) {
      if ([
        'known',
        'upload',
        'rotate',
        'verifiedListing',
      ].any((key) => ledger?.get(_source, key) != null)) {
        throw _absent;
      }
      // Never create the configured service root. A missing child must also
      // be absent from a successful listing of its closest existing parent.
      for (var i = _path.length - 1; i >= 0; i--) {
        final parent = await _find(_path.take(i).toList(), children: true);
        if (parent == null) continue;
        if (parent.containsKey(_path[i])) throw _changed;
        _missingFrom = i;
        return {};
      }
      throw const S3Error('未找到 WebDAV 服务目录，请检查地址和权限');
    }
    final result = <String, DavEntry>{};
    for (final e in all.entries) {
      final key = e.key;
      if (!key.endsWith('.json') ||
          !s3Uuid.hasMatch(key.substring(0, key.length - 5))) {
        if (RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-').hasMatch(key) ||
            key.endsWith('.json')) {
          throw invalidListing;
        }
        continue;
      }
      if (e.value.folder) throw invalidListing;
      if ((e.value.length ?? 0) > S3Wire.maxBytes) throw _tooLarge;
      result[key] = e.value;
    }
    if (result.length > (recovery ? 128 : 64)) throw _tooLarge;
    final known = ledger?.get(_source, 'known');
    if (known != null) {
      final previous = List<String>.from(jsonDecode(known));
      if (!result.keys.toSet().containsAll(previous)) throw _absent;
    }
    return result;
  }

  @override
  Future<List<String>> list() async {
    final current = await _scan();
    _files
      ..clear()
      ..addAll(current);
    _observed.clear();
    _sizes.clear();
    return current.keys.toList()..sort();
  }

  int? get missingFrom => _missingFrom;
  int? get userGap =>
      missing && _missingFrom! < config.root.length ? _missingFrom : null;

  /// A probe grant stops at the selected folder. It cannot create sync slots.
  Future<bool> createUserDirectory(int approved) async {
    await list();
    final start = userGap;
    if (start == null) return false;
    if (start < approved) throw _changed;
    final created = await _create(start, config.root.length);
    await list();
    if (userGap != null) throw _changed;
    return created;
  }

  Future<bool> _create(int start, int end) async {
    var created = false;
    if (recovery) throw _tooLarge;
    for (var i = start + 1; i <= end; i++) {
      final parts = _path.take(i).toList();
      final r = await _request('MKCOL', config.uri(parts, folder: true));
      if (r.status == 201) {
        created = true;
      } else if (r.status != 405) {
        throw const S3Error('无法创建同步目录，请检查写入权限');
      }
      if (await _find(parts) == null) throw _changed;
    }
    return created;
  }

  @override
  Future<void> initialize() async {
    final start = _missingFrom;
    if (start == null) return;
    await _create(start, _path.length);
    if ((await _scan()).isNotEmpty || missing) throw _changed;
  }

  String? _cached(String key, String? tag) {
    if (tag == null || _fresh) return null;
    try {
      final raw = ledger?.get(_source, 'cache:$key');
      if (raw == null) return null;
      final e = jsonDecode(raw);
      final String text = e['body'];
      if (e['tag'] == tag && e['hash'] == s3Hash(text)) return text;
    } catch (_) {}
    return null;
  }

  Future<String?> _read(String key, {bool force = false}) async {
    final tag = _files[key]?.tag;
    final cache = force ? null : _cached(key, tag);
    if (cache != null) {
      _observed[key] = tag;
      return cache;
    }
    String? validator;
    if (!force && !_fresh && tag == null && _files.containsKey(key)) {
      try {
        final v = strongTag(
          jsonDecode(ledger?.get(_source, 'cache:$key') ?? '{}')['tag'],
        );
        if (_cached(key, v) != null) validator = v;
      } catch (_) {
        /* A broken cache is a miss. */
      }
    }
    final r = await _request(
      'GET',
      _file(key),
      headers: {'Cache-Control': 'no-cache', 'If-None-Match': ?validator},
    );
    if (r.status == 304) {
      final stored = _cached(key, validator);
      if (validator == null ||
          stored == null ||
          r.etag != null && r.etag != validator) {
        throw _changed;
      }
      _observed[key] = validator;
      return stored;
    }
    if (r.status == 404) return null;
    if (r.status != 200 || r.body.isEmpty) {
      throw const S3Error('文件不完整，请检查网盘中的设备快照');
    }
    if (!force && tag != null && r.etag != null && tag != r.etag) {
      throw _changed;
    }
    _observed[key] = r.etag;
    return r.body;
  }

  @override
  Future<String?> read(String key) async {
    final value = await _read(key, force: _written == key);
    if (value == null && _files.containsKey(key)) {
      await _scan();
      throw _changed;
    }
    return value;
  }

  @override
  void accept(String key, String raw, int count) {
    _sizes[key] = (
      bytes: utf8.encode(raw).length,
      count: count,
      hash: s3Hash(raw),
    );
    _checkSize(_sizes);
    final tag = _observed[key];
    if (!_fresh &&
        tag != null &&
        (_files[key]?.tag == tag || _files[key]?.tag == null) &&
        ledger != null &&
        _guard != null &&
        _sizes[key]!.bytes < 4 * 1024 * 1024) {
      if (_cached(key, tag) == null) {
        ledger!.put(
          _source,
          'cache:$key',
          jsonEncode({'tag': tag, 'hash': s3Hash(raw), 'body': raw}),
        );
      }
    }
  }

  void _checkSize(Map<String, _Size> sizes) {
    final max = recovery ? 2 : 1;
    var bytes = 0, count = 0;
    for (final size in sizes.values) {
      if (size.bytes > S3Wire.maxBytes) throw _tooLarge;
      bytes += size.bytes;
      count += size.count;
    }
    if (bytes > max * 100 * 1024 * 1024 ||
        count > max * 500000 ||
        sizes.length > 64 * max) {
      throw _tooLarge;
    }
  }

  @override
  Future<void> verify(String key, String? replacement) async {
    final current = await _scan();
    if (missing ||
        current.length != _sizes.length ||
        !current.keys.toSet().containsAll(_sizes.keys)) {
      throw _changed;
    }
    for (final e in current.entries) {
      final tag = e.value.tag;
      if (tag != null && tag == _observed[e.key]) continue;
      final raw = await _read(e.key, force: true);
      if (raw == null || s3Hash(raw) != _sizes[e.key]!.hash) throw _changed;
    }
    final projected = {..._sizes};
    if (replacement != null) {
      final List entities = jsonDecode(replacement)['entities'];
      if (entities.where((e) => e['kind'] == 'task').length > 100000) {
        throw _tooLarge;
      }
      projected[key] = (
        bytes: utf8.encode(replacement).length,
        count: entities.length,
        hash: s3Hash(replacement),
      );
    }
    final retired = ledger?.get(_source, 'retired');
    if (retired != null) {
      for (final e in (jsonDecode(retired) as Map).entries) {
        final old = projected[e.key];
        final int bytes = e.value['bytes'], count = e.value['count'];
        projected[e.key] = (
          bytes: bytes > (old?.bytes ?? 0) ? bytes : old!.bytes,
          count: count > (old?.count ?? -1) ? count : old!.count,
          hash: '',
        );
      }
    }
    _checkSize(projected);
    if (replacement == null && !recovery) {
      _files
        ..clear()
        ..addAll(current);
      if (current.entries.any((e) => e.value.tag != _observed[e.key])) {
        // This endpoint does not supply the same validator on GET and PROPFIND.
        _files.clear();
      }
      ledger?.put(_source, 'known', jsonEncode(current.keys.toList()));
      ledger?.put(_source, 'backoff', null);
    }
  }

  @override
  Future<void> put(String key, String data) async {
    if (recovery || missing) throw _changed;
    final old = _sizes[key];
    if (old != null) {
      final raw = await _read(key, force: true);
      if (raw == null || s3Hash(raw) != old.hash) throw _changed;
    }
    final tag = _observed[key];
    final r = await _request(
      'PUT',
      _file(key),
      headers: {
        if (old == null) 'If-None-Match': '*',
        if (old != null && tag != null) 'If-Match': tag,
      },
      body: data,
    );
    if (!const {200, 201, 204}.contains(r.status)) throw pendingUpload;
    _written = key;
    ledger?.put(_source, 'cache:$key', null);
  }

  // Only reached from the separate remove confirmation. Probe using an
  // owned throwaway file outside devices, never an actual device snapshot.
  Future<void> _verifyDelete() async {
    if (_probedDelete) return;
    const denied = FileDeleteUnavailable('网盘未通过条件删除验证，未移除设备快照');
    final nonce = const Uuid().v4();
    final probe = config.uri([...config.root, 'sync', 'check-$nonce.tmp']);
    if ((await _request('GET', probe)).status != 404) throw denied;
    final created = await _request(
      'PUT',
      probe,
      headers: {'If-None-Match': '*'},
      body: nonce,
    );
    if (!const {200, 201, 204}.contains(created.status)) throw denied;
    final read = await _request('GET', probe);
    if (read.status != 200 || read.body != nonce || read.etag == null) {
      throw denied;
    }
    try {
      await _request('DELETE', probe, headers: {'If-Match': '"stale-$nonce"'});
      throw denied;
    } on DavError catch (e) {
      if (e.code != 412) throw denied;
    }
    final check = await _request('GET', probe);
    if (check.etag != read.etag || check.body != nonce) throw denied;
    final removed = await _request(
      'DELETE',
      probe,
      headers: {'If-Match': read.etag!},
    );
    if (!const {200, 204}.contains(removed.status) ||
        (await _request('GET', probe)).status != 404) {
      throw denied;
    }
    _probedDelete = true;
  }

  @override
  Future<void> remove(String key) async {
    final history = _historyFile.firstMatch(key);
    if (history != null) {
      if (recovery || _guard == null) throw _changed;
      final raw = await _read(key, force: true);
      if (raw == null) return;
      final etag = _observed[key];
      if (etag == null || s3Hash(raw) != history.group(2)) throw _changed;
      await _verifyDelete();
      final response = await _request(
        'DELETE',
        _file(key),
        headers: {'If-Match': etag},
      );
      if (!const {200, 204, 404}.contains(response.status)) throw _changed;
      return;
    }
    final tag = _observed[key];
    if (recovery || tag == null || _guard == null) {
      throw const S3Error('网盘不支持安全移除设备快照');
    }
    await _verifyDelete();
    final raw = await _read(key, force: true);
    if (raw == null ||
        tag != _observed[key] ||
        s3Hash(raw) != _sizes[key]?.hash) {
      throw _changed;
    }
    final r = await _request('DELETE', _file(key), headers: {'If-Match': tag});
    if (!const {200, 204}.contains(r.status) ||
        await _read(key, force: true) != null) {
      throw _changed;
    }
    ledger?.put(_source, 'cache:$key', null);
    final known = ledger?.get(_source, 'known');
    if (known != null) {
      ledger?.put(
        _source,
        'known',
        jsonEncode(List<String>.from(jsonDecode(known))..remove(key)),
      );
    }
  }
}
