// Validate before parsing: Uri may resolve dot segments during parsing.
// Service roots keep reverse proxy prefixes; user directories are always
// relative and never allowed to replace the authenticated origin.
import 'dart:convert';
import 'file_store.dart';
import 's3_wire.dart';

enum WebDavProvider {
  nutstore('坚果云'),
  nextcloud('Nextcloud'),
  synology('群晖 NAS'),
  custom('自定义 WebDAV');

  const WebDavProvider(this.label);
  final String label;
  String get example => switch (this) {
    nutstore => 'https://dav.jianguoyun.com/dav/',
    nextcloud => 'https://cloud.example.org/remote.php/dav/files/user/',
    synology => 'https://nas.example.org:5006/private/',
    custom => 'https://example.org/dav/',
  };
}

const _badPath = S3Error('请检查 WebDAV 地址和目录，不能跨越服务路径');
final _control = RegExp(r'[\x00-\x1f\x7f\\]');
void checkDavPath(String value) {
  if (_control.hasMatch(value) ||
      RegExp(
        r'%(?:25)*(?:2f|5c|00|0a|0d)',
        caseSensitive: false,
      ).hasMatch(value)) {
    throw _badPath;
  }
  for (final part in value.split('/')) {
    final s = part.replaceAll(RegExp(r'%(?:25)*2e', caseSensitive: false), '.');
    if (s.trim() == '.' || s.trim() == '..') throw _badPath;
  }
}

List<String> davSegments(Uri uri) {
  final parts = [...uri.pathSegments];
  if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
  for (final part in parts) {
    if (part.isEmpty || part.contains('/')) throw _badPath;
    checkDavPath(part);
  }
  return parts;
}

/// The login name is part of location identity. The password never is.
class WebDavConfig implements FileLocation {
  factory WebDavConfig({
    required String address,
    required String username,
    String directory = '/Qinghui/',
    WebDavProvider provider = WebDavProvider.custom,
  }) {
    try {
      final input = address.trim();
      checkDavPath(input);
      final base = Uri.parse(input);
      if (base.scheme != 'https' ||
          base.host.isEmpty ||
          base.hasFragment ||
          base.hasQuery ||
          base.userInfo.isNotEmpty ||
          base.authority.contains('@') ||
          base.port < 1 ||
          base.port > 65535 ||
          RegExp(r'\s').hasMatch(base.host)) {
        throw const S3Error('请输入完整的 HTTPS WebDAV 目录地址，不要包含密码或分享参数');
      }
      if (username.trim().isEmpty ||
          username.contains(':') ||
          _control.hasMatch(username)) {
        throw const S3Error('请填写有效的 WebDAV 用户名');
      }
      checkDavPath(directory);
      final clean = directory.trim().replaceAll(RegExp(r'^/|/$'), '');
      checkDavPath(clean);
      final root = clean.split('/');
      if (root.any((part) => part.trim().isEmpty) || clean.contains('://')) {
        throw _badPath;
      }
      final addr = base.replace(pathSegments: [...davSegments(base), '']);
      return WebDavConfig._(addr, username, List.unmodifiable(root), provider);
    } on S3Error {
      rethrow;
    } catch (_) {
      throw _badPath;
    }
  }
  WebDavConfig._(
    this.base,
    this.username,
    this.root,
    this.provider, [
    this.deltaSpace,
    this._grant,
  ]);
  @override
  final String? deltaSpace;
  final String? _grant;
  @override
  WebDavConfig withDelta(String space, String grant) =>
      WebDavConfig._(base, username, root, provider, space, grant);
  final Uri base;
  final String username;
  final List<String> root;
  final WebDavProvider provider;
  String get directory => '/${root.join('/')}/';
  List<String> get devices => [...root, 'sync', 'devices'];
  Uri uri(List<String> relative, {bool folder = false}) {
    for (final segment in relative) {
      if (segment.isEmpty || segment.contains('/')) throw _badPath;
      checkDavPath(segment);
    }
    final target = base.replace(
      pathSegments: [...davSegments(base), ...relative, if (folder) ''],
    );
    checkTarget(target);
    return target;
  }

  /// Check the actual URI after normalization, including proxy path segments.
  void checkTarget(Uri url) {
    final prefix = davSegments(base), parts = davSegments(url);
    if (url.origin != base.origin ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        parts.length < prefix.length) {
      throw _badPath;
    }
    for (var i = 0; i < prefix.length; i++) {
      if (parts[i] != prefix[i]) throw _badPath;
    }
  }

  Uri get target => uri(root, folder: true);
  @override
  String get format => 'qinghui.tasks.webdav.sync';
  @override
  String get channel => 'webdav';
  @override
  String? get legacyKey => null;
  @override
  String get service => source;
  @override
  String get source => deltaSpace == null
      ? storageSource
      : s3Hash(jsonEncode([storageSource, deltaSpace, _grant]));
  @override
  String get storageSource => s3Hash(
    jsonEncode(['webdav', 1, base.origin, davSegments(base), username, root]),
  );
  @override
  String slotKey(String writer) {
    if (!s3Uuid.hasMatch(writer)) throw _badPath;
    return '$writer.json';
  }

  @override
  void checkKeyLength() {
    if (root.length > 24 || target.toString().length > 4096) {
      throw const S3Error('同步目录过长，请缩短后重试');
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    if (deltaSpace != null) ...{'space': deltaSpace, 'grant': _grant},
    'address': base.toString(),
    'username': username,
    'directory': directory,
    'provider': provider.name,
  };
  factory WebDavConfig.fromJson(Map<String, dynamic> j) {
    final parsed = WebDavConfig(
      address: j['address'],
      username: j['username'],
      directory: j['directory'],
      provider: WebDavProvider.values.byName(j['provider']),
    );
    if (j['space'] == null) return parsed;
    if (!s3Uuid.hasMatch(j['space']) || !s3Uuid.hasMatch(j['grant'])) {
      throw _badPath;
    }
    return parsed.withDelta(j['space'], j['grant']);
  }
}
