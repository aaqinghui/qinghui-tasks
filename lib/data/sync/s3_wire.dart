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

/// Only this controlled text may be shown to the user.
class S3Error implements Exception {
  const S3Error(this.message);
  final String message;
  @override
  String toString() => message;
}

enum S3Style { auto, virtual, path }

String s3Hash(String value) => sha256.convert(utf8.encode(value)).toString();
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
class S3Config {
  factory S3Config({
    required String endpoint,
    required String region,
    required String bucket,
    required String key,
    S3Style style = S3Style.auto,
    bool allowInsecure = false,
  }) {
    endpoint = endpoint.trim();
    region = region.trim();
    bucket = bucket.trim();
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
      throw const S3Error('请检查 Bucket 名称，COS 需包含 APPID');
    }
    if (key.isEmpty ||
        key.contains(RegExp(r'[\s\x00-\x1f\x7f?#&\\]')) ||
        key.split('/').any((s) => s.isEmpty || s == '.' || s == '..') ||
        utf8.encode(key).length > 960) {
      throw const S3Error('请检查对象路径，不能包含空格、空目录或相对路径');
    }
    final local =
        u.host == 'localhost' || InternetAddress.tryParse(u.host) != null;
    if (local && style == S3Style.virtual) throw const S3Error('IP 地址请使用路径式寻址');
    final virtual = style == S3Style.virtual || style == S3Style.auto && !local;
    final base = u.host.startsWith('$bucket.') && !local
        ? u.host.substring(bucket.length + 1)
        : u.host;
    return S3Config._(
      u.replace(host: base, path: ''),
      region,
      bucket,
      key,
      style,
      virtual,
    );
  }
  S3Config._(
    this.origin,
    this.region,
    this.bucket,
    this.key,
    this.style,
    this.virtual,
  );
  final Uri origin;
  final String region, bucket, key;
  final S3Style style;
  final bool virtual;
  String get prefix => '$key.sync/devices/';
  String get service => s3Hash(jsonEncode([origin.toString(), region]));
  String get source => s3Hash(jsonEncode([service, bucket, key]));
  Uri uri(String object, {Map<String, String>? query}) {
    final segments = [if (!virtual) bucket, ...object.split('/')];
    final path =
        '/${segments.map((s) => Uri.encodeComponent(s).replaceAllMapped(RegExp("[!'()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}')).join('/')}';
    return origin.replace(
      host: virtual ? '$bucket.${origin.host}' : origin.host,
      path: path,
      queryParameters: query,
    );
  }

  Map<String, dynamic> toJson() => {
    'endpoint': origin.toString(),
    'region': region,
    'bucket': bucket,
    'key': key,
    'style': style.name,
    'allowInsecure': origin.scheme == 'http',
  };
  factory S3Config.fromJson(Map<String, dynamic> j) => S3Config(
    endpoint: j['endpoint'],
    region: j['region'],
    bucket: j['bucket'],
    key: j['key'],
    style: S3Style.values.byName(j['style']),
    allowInsecure: j['allowInsecure'] == true,
  );
}

/// A missing object is distinct from an unreadable or truncated response.
abstract interface class S3Objects {
  Future<List<String>> list();
  Future<String?> read(String key);
  Future<void> put(String key, String data);
  Future<void> remove(String key);
  void close();
}

/// The signer never receives an arbitrary URL from the network.
class S3Wire implements S3Objects {
  S3Wire(this.config, String access, String secret, {http.Client? client})
    : _client = client ?? http.Client(),
      _signer = AWSSigV4Signer(
        credentialsProvider: AWSCredentialsProvider(
          AWSCredentials(access, secret),
        ),
      );
  final S3Config config;
  final http.Client _client;
  final AWSSigV4Signer _signer;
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
      return await _exchange(method, key, query, body).timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          close();
          throw const S3Error('连接超时，请检查网络后重试');
        },
      );
    } on S3Error {
      rethrow;
    } catch (_) {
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
    final signed = await _signer.sign(
      AWSHttpRequest(
        method: method,
        uri: uri,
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
    if (status >= 200 && status < 300) return text;
    final code = RegExp(
      r'<Code>\s*([A-Za-z0-9]+)\s*</Code>',
    ).firstMatch(text)?.group(1);
    if (status == 404 &&
        method == AWSHttpMethod.get &&
        key.isNotEmpty &&
        (code == 'NoSuchKey' || text.trim().isEmpty)) {
      return null;
    }
    throw S3Error(switch (code) {
      'PathStyleDomainForbidden' => '此桶要求虚拟主机寻址，请选择自动或虚拟主机式',
      'SignatureDoesNotMatch' ||
      'InvalidAccessKeyId' => '签名不匹配，请检查访问密钥、Region 和服务地址',
      'RequestTimeTooSkewed' => '设备时间偏差过大，请校准时间',
      'NoSuchBucket' => '存储桶不存在，请检查 Bucket 和服务地址',
      'AuthorizationHeaderMalformed' ||
      'PermanentRedirect' => '请检查存储桶所在的 Region 和服务地址',
      _ when status >= 300 && status < 400 => '服务要求跳转，请检查 Region 和服务地址',
      _ when status == 403 => '访问被拒绝，请检查密钥和存储桶的列举、读取及写入权限',
      _ => 'S3 请求失败（HTTP $status）',
    });
  }

  @override
  Future<List<String>> list() async {
    final keys = <String>{}, tokens = <String>{};
    String? token;
    for (var page = 0; page < 100; page++) {
      final data = await _request(
        AWSHttpMethod.get,
        '',
        query: {
          'list-type': '2',
          'prefix': config.prefix,
          'continuation-token': ?token,
        },
      );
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
          if (key.startsWith(config.prefix) &&
              key.endsWith('.json') &&
              s3Uuid.hasMatch(
                key.substring(config.prefix.length, key.length - 5),
              )) {
            keys.add(key);
          }
        }
        if (keys.length > 64) throw const S3Error('设备快照超过 64 份，请检查同步路径');
        final more = root.getElement('IsTruncated')?.innerText.trim();
        if (more == 'false') return keys.toList()..sort();
        token = root.getElement('NextContinuationToken')?.innerText;
        if (more != 'true' ||
            token == null ||
            token.isEmpty ||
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
