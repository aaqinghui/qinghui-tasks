// SDK-signed S3 requests with a bounded streaming transport. The service
// authority is validated before accessing credentials. Redirects must never
// forward authentication to a different host.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:aws_common/aws_common.dart';
import 'package:aws_signature_v4/aws_signature_v4.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import '../database/sync_ledger.dart';
import 'file_store.dart';

/// Only this controlled text may be shown to the user.
class S3Error implements Exception {
  const S3Error(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reading and writing tasks can remain available without safe deletion.
class FileDeleteUnavailable extends S3Error {
  const FileDeleteUnavailable(super.message);
}

enum S3Style { auto, virtual, path }

const pendingUpload = S3Error('上传结果待确认，请重试同步以核对云端快照');

/// Presets only describe local connection defaults. The service and source
/// identities continue to depend on the actual endpoint, not this label.
enum S3Provider {
  aws('AWS S3', [
    'us-east-1',
    'us-west-2',
    'ap-southeast-1',
    'ap-northeast-1',
    'cn-north-1',
    'cn-northwest-1',
  ]),
  cos('腾讯云 COS', [
    'ap-shanghai',
    'ap-beijing',
    'ap-guangzhou',
    'ap-chengdu',
    'ap-hongkong',
    'ap-singapore',
  ]),
  oss('阿里云 OSS', [
    'cn-hangzhou',
    'cn-shanghai',
    'cn-beijing',
    'cn-shenzhen',
    'cn-hongkong',
    'ap-southeast-1',
  ]),
  kodo('七牛云 Kodo', [
    'cn-east-1',
    'cn-east-2',
    'cn-north-1',
    'cn-south-1',
    'us-north-1',
    'ap-southeast-1',
    'ap-southeast-2',
    'ap-southeast-3',
  ]),
  minio('MinIO', []),
  custom('其他 S3 兼容存储', []);

  const S3Provider(this.label, this.regions);
  final String label;
  final List<String> regions;
  bool get virtualOnly => this == cos || this == oss;
  S3Style get defaultStyle => switch (this) {
    minio => S3Style.path,
    cos || oss => S3Style.virtual,
    _ => S3Style.auto,
  };

  /// Null allows an editable service address. Region choices are suggestions
  /// so newly opened regions can be entered without waiting for an app update.
  String? endpointFor(String region) => switch (this) {
    aws => 's3.$region.amazonaws.com${region.startsWith('cn-') ? '.cn' : ''}',
    cos => 'cos.$region.myqcloud.com',
    oss => 's3.oss-$region.aliyuncs.com',
    kodo => 's3.$region.qiniucs.com',
    _ => null,
  };
}

String s3Hash(String value) => sha256.convert(utf8.encode(value)).toString();

/// Shared file records identify the verified space, never a device grant.
/// The local ledger and all consent checks continue to use [FileLocation.source].
extension FileRecordIdentity on FileLocation {
  String get sharedSource => deltaSpace == null
      ? source
      : s3Hash(jsonEncode([storageSource, deltaSpace]));
}

final s3Uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

bool _privateHost(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null) return host == 'localhost';
  if (ip.isLoopback) return true;
  final bytes = ip.rawAddress;
  if (bytes.length != 4) return false;
  return bytes[0] == 10 ||
      bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31 ||
      bytes[0] == 192 && bytes[1] == 168;
}

/// HTTPS is the default, with explicit opt-in for private test networks.
/// A user-supplied bucket prefix
/// is normalized once so the signed host and the outgoing URI always match.
class S3Config implements FileLocation {
  @override
  String get format => 'qinghui.tasks.s3.sync';
  @override
  String get channel => 's3';
  @override
  String get legacyKey => key;
  factory S3Config({
    required String endpoint,
    required String region,
    required String bucket,
    required String key,
    S3Provider provider = S3Provider.custom,
    S3Style? style,
    bool allowInsecure = false,
  }) => S3Config._parse(
    endpoint: endpoint,
    region: region,
    bucket: bucket,
    key: key,
    provider: provider,
    style: style,
    allowInsecure: allowInsecure,
  );

  factory S3Config._parse({
    required String endpoint,
    required String region,
    required String bucket,
    required String key,
    required S3Provider provider,
    required S3Style? style,
    required bool allowInsecure,
    bool restoring = false,
  }) {
    endpoint = endpoint.trim();
    region = region.trim();
    bucket = bucket.trim();
    style ??= provider.defaultStyle;
    key = key.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    final u = Uri.tryParse(
      endpoint.contains('://') ? endpoint : 'https://$endpoint',
    );
    if (u == null ||
        !(u.scheme == 'https' ||
            (u.scheme == 'http' && allowInsecure && _privateHost(u.host))) ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        u.hasFragment ||
        u.hasQuery ||
        (u.path.isNotEmpty && u.path != '/') ||
        endpoint.contains(RegExp(r'[\s\\@%]')) ||
        u.port < 1 ||
        u.port > 65535) {
      throw const S3Error('请输入 HTTPS 服务地址，不含路径、账号或查询参数');
    }
    if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$').hasMatch(region)) {
      throw const S3Error('请检查 Region');
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$').hasMatch(bucket) ||
        bucket.contains('..') ||
        InternetAddress.tryParse(bucket) != null) {
      throw const S3Error('请检查 Bucket 名称');
    }
    if (provider == S3Provider.cos && !RegExp(r'-\d+$').hasMatch(bucket)) {
      throw const S3Error('腾讯云 COS 桶名须包含数字 APPID');
    }
    if (key.isEmpty ||
        key.contains(RegExp(r'[\s\x00-\x1f\x7f?#&\\]')) ||
        key.split('/').any((s) => s.isEmpty || s == '.' || s == '..')) {
      throw const S3Error('请检查对象路径，不能包含空格、空目录或相对路径');
    }
    final local =
        u.host == 'localhost' || InternetAddress.tryParse(u.host) != null;
    if (local && style == S3Style.virtual) throw const S3Error('IP 地址请使用路径式寻址');
    final dottedAws = provider == S3Provider.aws && bucket.contains('.');
    if (dottedAws && style == S3Style.virtual) {
      throw const S3Error('AWS 桶名含点，请选择自动或路径式以匹配 HTTPS 证书');
    }
    final virtual =
        style == S3Style.virtual ||
        style == S3Style.auto && !local && !dottedAws;
    // A path-style endpoint may start with the bucket name by coincidence.
    // Removing that label would change both the signed host and credential scope.
    final generated = provider.endpointFor(region);
    final base = virtual && u.host != generated && u.host.startsWith('$bucket.')
        ? u.host.substring(bucket.length + 1)
        : u.host;
    if (generated != null &&
        (base != generated || u.hasPort || u.scheme != 'https')) {
      throw const S3Error('请核对服务商与 Region，其他地址请选择自定义服务');
    }
    final result = S3Config._(
      u.replace(host: base, path: ''),
      region,
      bucket,
      key,
      style,
      virtual,
      provider,
    );
    // Previously accepted settings must still open for correction. Recheck
    // the restrictions at the request boundary, including automatic sync.
    if (!restoring) {
      result._checkAddress();
      result.checkKeyLength();
    }
    return result;
  }
  static final _oss = RegExp(r'^(?:.+\.)?s3\.oss-([a-z0-9-]+)\.aliyuncs\.com$');
  void _checkAddress() {
    final ossRegion = _oss.firstMatch(origin.host)?.group(1);
    if ((provider.virtualOnly || ossRegion != null) && !virtual) {
      throw const S3Error('此服务要求虚拟主机式寻址');
    }
    if (ossRegion != null && ossRegion != region) {
      throw const S3Error('请核对阿里云 OSS 地址与 Region');
    }
  }

  S3Config._(
    this.origin,
    this.region,
    this.bucket,
    this.key,
    this.style,
    this.virtual,
    this.provider, [
    this.deltaSpace,
    this._grant,
  ]);
  @override
  final String? deltaSpace;
  final String? _grant;
  @override
  S3Config withDelta(String space, String grant) => S3Config._(
    origin,
    region,
    bucket,
    key,
    style,
    virtual,
    provider,
    space,
    grant,
  );
  final S3Provider provider;
  final Uri origin;
  final String region, bucket, key;
  final S3Style style;
  final bool virtual;
  String get prefix => '$key.sync/devices/';
  @override
  String slotKey(String writer) => '$prefix$writer.json';

  /// Count the complete unescaped object name, including the writer UUID.
  /// The longer migration key applies only when upgrading the snapshot format.
  @override
  void checkKeyLength({bool migration = false}) {
    const writer = '00000000-0000-4000-8000-000000000000';
    final longest = migration
        ? '$key.sync/v2/migrations/$writer/9223372036854775807-${'0' * 64}.json'
        : slotKey(writer);
    final bytes = utf8.encode(longest).length;
    final limit = _oss.hasMatch(origin.host)
        ? 1023
        : RegExp(r'^cos\.[a-z0-9-]+\.myqcloud\.com$').hasMatch(origin.host)
        ? 850
        : 1024;
    if (bytes > limit) {
      final available = limit - (bytes - utf8.encode(key).length);
      throw S3Error('对象路径过长，最多 $available 个 UTF-8 字节，请缩短后重试');
    }
  }

  @override
  String get service => s3Hash(jsonEncode([origin.toString(), region]));
  @override
  String get storageSource => s3Hash(jsonEncode([service, bucket, key]));
  @override
  String get source => deltaSpace == null
      ? storageSource
      : s3Hash(jsonEncode([storageSource, deltaSpace, _grant]));
  Uri uri(String object, {Map<String, String>? query}) {
    _checkAddress();
    final segments = [if (!virtual) bucket, ...object.split('/')];
    final path =
        '/${segments.map((s) => Uri.encodeComponent(s).replaceAllMapped(RegExp("[!'()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}')).join('/')}';
    return origin.replace(
      host: virtual ? '$bucket.${origin.host}' : origin.host,
      path: path,
      queryParameters: query,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    if (deltaSpace != null) ...{'space': deltaSpace, 'grant': _grant},
    'provider': provider.name,
    'endpoint': origin.toString(),
    'region': region,
    'bucket': bucket,
    'key': key,
    'style': style.name,
    'allowInsecure': origin.scheme == 'http',
  };
  factory S3Config.fromJson(Map<String, dynamic> j) {
    final parsed = S3Config._parse(
      restoring: true,
      provider: S3Provider.values.byName(j['provider'] ?? 'custom'),
      endpoint: j['endpoint'],
      region: j['region'],
      bucket: j['bucket'],
      key: j['key'],
      style: S3Style.values.byName(j['style']),
      allowInsecure: j['allowInsecure'] == true,
    );
    if (j['space'] == null) return parsed;
    if (!s3Uuid.hasMatch(j['space']) || !s3Uuid.hasMatch(j['grant'])) {
      throw const S3Error('请重新核对同步空间');
    }
    return parsed.withDelta(j['space'], j['grant']);
  }
}

/// A missing object is distinct from an unreadable or truncated response.
typedef S3Objects = FileStore;

/// The signer never receives an arbitrary URL from the network.
class S3Wire implements S3Objects, DeltaWire {
  S3Wire(this.config, String access, String secret, {http.Client? client})
    : _client = client ?? http.Client(),
      _signer = AWSSigV4Signer(
        credentialsProvider: AWSCredentialsProvider(
          AWSCredentials(access, secret),
        ),
      );
  final S3Config config;
  SyncLedger? ledger;
  final http.Client _client;
  final AWSSigV4Signer _signer;
  // Only the private matrix namespace uses conditional replacement. Capture
  // the validator from the immediately preceding checked GET on this wire.
  final _matrixConditions = <String, Map<String, String>>{};
  static const maxBytes = 25 * 1024 * 1024;
  @override
  void close() => _client.close();

  Future<String?> _request(
    AWSHttpMethod method,
    String key, {
    Map<String, String>? query,
    String? body,
  }) async {
    try {
      final after =
          int.tryParse(ledger?.get(config.source, 's3:retryAfter') ?? '') ?? 0;
      final wait = after - DateTime.now().millisecondsSinceEpoch;
      if (wait > 0) throw S3Error('存储服务限流，请在 ${(wait / 1000).ceil()} 秒后重试');
      return await _exchange(method, key, query, body).timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          close();
          throw method == AWSHttpMethod.put
              ? pendingUpload
              : const S3Error('连接超时，请检查网络后重试');
        },
      );
    } on S3Error {
      rethrow;
    } catch (_) {
      if (method == AWSHttpMethod.put) throw pendingUpload;
      throw const S3Error('无法连接 S3，请检查网络、地址和证书');
    }
  }

  Future<String?> _exchange(
    AWSHttpMethod method,
    String key,
    Map<String, String>? query,
    String? body,
  ) async {
    final uri = config.uri(key, query: query);
    final bytes = body == null ? <int>[] : utf8.encode(body);
    if (bytes.length > maxBytes) throw const S3Error('设备快照超过 25 MB');
    final matrixSlot = key.startsWith(
      '${config.key}.sync/matrix-rules/v1/devices/',
    );
    final conditions = matrixSlot && method == AWSHttpMethod.put
        ? _matrixConditions.remove(key)
        : null;
    final signed = await _signer.sign(
      AWSHttpRequest(
        method: method,
        uri: uri,
        headers: conditions ?? const {},
        body: bytes,
        followRedirects: false,
      ),
      credentialScope: AWSCredentialScope(
        region: config.region,
        service: AWSService.s3,
      ),
      serviceConfiguration: S3ServiceConfiguration(),
    );
    // The signed SDK request reconstructs options. Enforce the redirect policy
    // at the actual transport boundary even if the signer drops that option.
    final request = http.Request(method.name.toUpperCase(), uri)
      ..followRedirects = false
      ..bodyBytes = bytes;
    request.headers.addAll(signed.headers);
    final response = await _client.send(request);
    final status = response.statusCode;
    if (status == 429 || status == 503) {
      final header = response.headers['retry-after'] ?? '';
      final now = DateTime.now().toUtc();
      int? seconds = int.tryParse(header);
      if (seconds == null && header.isNotEmpty) {
        try {
          seconds = HttpDate.parse(header).difference(now).inSeconds + 1;
        } on HttpException {
          // Invalid server hints fall back to the conservative retry window.
        }
      }
      final delay = (seconds ?? 60).clamp(1, 86400 * 30);
      ledger?.put(
        config.source,
        's3:retryAfter',
        '${now.millisecondsSinceEpoch + delay * 1000}',
      );
      await response.stream.listen(null).cancel();
      if (method == AWSHttpMethod.put && status == 503) throw pendingUpload;
      throw S3Error('存储服务繁忙，请在 $delay 秒后重试');
    }
    final limit = status >= 300
        ? 65536
        : query != null
        ? 2 * 1024 * 1024
        : maxBytes;
    if ((response.contentLength ?? 0) > limit) {
      throw const S3Error('S3 响应过大，已停止同步');
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (data.length + chunk.length > limit) {
        throw const S3Error('S3 响应过大，已停止同步');
      }
      data.add(chunk);
    }
    final text = utf8.decode(data.takeBytes(), allowMalformed: status >= 300);
    if (status >= 200 && status < 300) {
      if (matrixSlot && method == AWSHttpMethod.get) {
        final tag = response.headers['etag'];
        _matrixConditions.remove(key);
        if (tag != null && tag.isNotEmpty && !tag.startsWith('W/')) {
          _matrixConditions[key] = {'if-match': tag};
        }
      }
      return text;
    }
    final code = RegExp(
      r'<Code>\s*([A-Za-z0-9]+)\s*</Code>',
    ).firstMatch(text)?.group(1);
    if (status == 404 &&
        method == AWSHttpMethod.get &&
        key.isNotEmpty &&
        (code == 'NoSuchKey' || text.trim().isEmpty)) {
      if (matrixSlot) _matrixConditions[key] = {'if-none-match': '*'};
      return null;
    }
    if (method == AWSHttpMethod.delete &&
        const {403, 405, 501}.contains(status)) {
      throw const FileDeleteUnavailable('存储桶不允许安全删除历史分块');
    }
    if (status >= 500 && method == AWSHttpMethod.put) throw pendingUpload;
    final operation = switch (method) {
      AWSHttpMethod.put => '写入',
      AWSHttpMethod.delete => '删除',
      _ => query == null ? '读取' : '列举',
    };
    throw S3Error(switch (code) {
      _
          when S3Config._oss.hasMatch(config.origin.host) &&
              text.contains('0002-00000033') =>
        '请确认阿里云 OSS 已开启 S3 V4 签名认证',
      'KeyTooLong' || 'KeyTooLongError' => '对象路径超出服务限制，请缩短路径',
      'PathStyleDomainForbidden' => '此桶要求虚拟主机寻址，请选择自动或虚拟主机式',
      'SignatureDoesNotMatch' ||
      'InvalidAccessKeyId' => '签名不匹配，请检查访问密钥、Region 和服务地址',
      'RequestTimeTooSkewed' => '设备时间偏差过大，请校准时间',
      'NoSuchBucket' => '存储桶不存在，请检查 Bucket 和服务地址',
      'AuthorizationHeaderMalformed' ||
      'PermanentRedirect' => '请检查存储桶所在的 Region 和服务地址',
      _ when status >= 300 && status < 400 => '服务要求跳转，请检查 Region 和服务地址',
      _ when status == 403 => '访问被拒绝，请检查密钥和存储桶的$operation权限',
      _ => 'S3 请求失败（HTTP $status）',
    });
  }

  /// Calendar directories are not task writer slots. Never fetch a body
  /// during discovery or trust an arbitrary server-provided path.
  String _deltaKey(String path) {
    final key = '${config.key}.sync/delta/v1/${deltaSegments(path).join('/')}';
    if (utf8.encode(key).length > 850) throw const S3Error('增量路径过长，请缩短对象路径');
    return key;
  }

  @override
  Future<String?> deltaRead(String path) => read(_deltaKey(path));
  @override
  Future<void> deltaWrite(String path, String body, void Function() guard) {
    guard();
    return put(_deltaKey(path), body);
  }

  @override
  Future<List<String>> deltaNames(String folder) async {
    final prefix = '${_deltaKey(folder)}/';
    final keys = <String>{}, seen = <String>{};
    String? token;
    const error = S3Error('增量目录不完整或超限，请核对存储位置');
    for (var page = 0; page < 100; page++) {
      final raw = await _request(
        AWSHttpMethod.get,
        '',
        query: {
          'list-type': '2',
          'prefix': prefix,
          'continuation-token': ?token,
        },
      );
      if (raw == null || raw.contains('<!DOCTYPE')) throw error;
      final root = XmlDocument.parse(raw).rootElement;
      if (root.name.local != 'ListBucketResult') throw error;
      for (final item in root.findElements('Contents')) {
        final full = item.getElement('Key')?.innerText;
        if (full == null || !full.startsWith(prefix)) throw error;
        final name = full.substring(prefix.length);
        if (name.isEmpty) continue;
        if (name.contains('/') || !keys.add(name) || keys.length > 128) {
          throw error;
        }
      }
      final more = root.getElement('IsTruncated')?.innerText.trim();
      if (more == 'false') return keys.toList()..sort();
      token = root.getElement('NextContinuationToken')?.innerText;
      if (more != 'true' ||
          token == null ||
          token.isEmpty ||
          !seen.add(token)) {
        throw error;
      }
    }
    throw error;
  }

  Future<List<String>> calendarKeys(String? id, void Function() check) async {
    if (id != null && !s3Uuid.hasMatch(id)) throw const S3Error('日历编号无效');
    final prefix =
        '${config.key}.sync/file-calendars/v1/${id == null ? "" : "$id/manifests/"}';
    final ids = <String>{}, seen = <String>{};
    String? token;
    for (int page = 0; page < 100; page++) {
      check();
      final raw = await _request(
        AWSHttpMethod.get,
        '',
        query: {
          'list-type': '2',
          'delimiter': '/',
          'prefix': prefix,
          'continuation-token': ?token,
        },
      );
      if (raw == null || raw.contains('<!DOCTYPE')) {
        throw const S3Error('日历目录不完整');
      }
      final root = XmlDocument.parse(raw).rootElement;
      if (root.name.local != 'ListBucketResult') {
        throw const S3Error('日历目录响应无效');
      }
      for (final row in root.findElements(
        id == null ? 'CommonPrefixes' : 'Contents',
      )) {
        final full = row.getElement(id == null ? 'Prefix' : 'Key')!.innerText;
        final suffix = id == null ? '/' : '.json';
        if (!full.startsWith(prefix) || !full.endsWith(suffix)) {
          throw const S3Error('日历目录不完整');
        }
        final key = full.substring(prefix.length, full.length - suffix.length);
        if (!s3Uuid.hasMatch(key) ||
            !ids.add(key) ||
            ids.length > (id == null ? 256 : 64)) {
          throw const S3Error('日历目录超限或重复');
        }
      }
      final more = root.getElement('IsTruncated')?.innerText.trim();
      if (more == 'false') return ids.toList()..sort();
      token = root.getElement('NextContinuationToken')?.innerText;
      if (more != 'true' ||
          token == null ||
          token.isEmpty ||
          !seen.add(token)) {
        break;
      }
    }
    throw const S3Error('日历目录分页不完整');
  }

  @override
  Future<List<String>> list() => listSlots(config.prefix);

  /// Only callers with a versioned layout may select another device prefix.
  Future<List<String>> listSlots(String prefix, {int maxKeys = 64}) async {
    final keys = <String>{}, tokens = <String>{};
    String? token;
    for (var page = 0; page < 100; page++) {
      final String? data;
      try {
        data = await _request(
          AWSHttpMethod.get,
          '',
          query: {
            'list-type': '2',
            'prefix': prefix,
            'continuation-token': ?token,
          },
        );
      } on S3Error catch (e) {
        if (page == 0) rethrow;
        throw S3Error('设备列表分页失败，${e.message}');
      }
      try {
        if (data == null || data.contains('<!DOCTYPE')) {
          throw const FormatException();
        }
        final root = XmlDocument.parse(data).rootElement;
        if (root.name.local != 'ListBucketResult') {
          throw const FormatException();
        }
        for (final entry in root.findElements('Contents')) {
          final key = entry.getElement('Key')!.innerText;
          if (key.startsWith(prefix) &&
              key.endsWith('.json') &&
              s3Uuid.hasMatch(key.substring(prefix.length, key.length - 5))) {
            keys.add(key);
          }
        }
        if (keys.length > maxKeys) {
          throw S3Error(maxKeys == 64 ? '设备快照超过 64 份，请检查同步路径' : '昵称版本数量超过上限');
        }
        final more = root.getElement('IsTruncated')?.innerText.trim();
        if (more == 'false') return keys.toList()..sort();
        token = root.getElement('NextContinuationToken')?.innerText;
        if (more != 'true' ||
            token == null ||
            token.trim().isEmpty ||
            !tokens.add(token)) {
          throw const FormatException();
        }
      } on S3Error {
        rethrow;
      } catch (_) {
        throw const S3Error('存储桶列表无效，请检查 S3 地址和分页支持');
      }
    }
    throw const S3Error('设备列表分页过多，已停止同步');
  }

  @override
  Future<String?> read(String key) => _request(AWSHttpMethod.get, key);
  @override
  Future<void> put(String key, String data) async {
    await _request(AWSHttpMethod.put, key, body: data);
  }

  @override
  Future<void> remove(String key) async {
    await _request(AWSHttpMethod.delete, key);
  }
}
