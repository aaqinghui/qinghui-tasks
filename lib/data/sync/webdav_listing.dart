// RFC 4918 multi-status is a property report, not an all-or-nothing success.
// The response href is never requested. Only an exact direct child's name
// is allowed to participate in the authenticated request builder.
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';
import 's3_wire.dart';
import 'webdav_config.dart';

typedef DavEntry = ({bool folder, String? tag, int? length});
const invalidListing = S3Error('WebDAV 目录信息不完整，请检查路径、权限或服务兼容性');

String? strongTag(String? raw) {
  final value = raw?.trim();
  if (value == null || !RegExp(r'^"[^"\x00-\x20\x7f]*"$').hasMatch(value)) {
    return null;
  }
  return value;
}

extension _DavChildren on XmlElement {
  Iterable<XmlElement> dav(String local) =>
      findElements(local, namespaceUri: 'DAV:');
  int get status {
    final parts = dav('status').single.innerText.trim().split(RegExp(r'\s+'));
    if (!parts.first.startsWith('HTTP/')) throw invalidListing;
    return int.parse(parts[1]);
  }
}

/// The root must appear exactly once, including for an empty collection.
Map<String, DavEntry> parseDavListing(
  String body,
  Uri directory, {
  required bool children,
}) {
  try {
    if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(body)) {
      throw invalidListing;
    }
    var depth = 0;
    for (final event in parseEvents(body)) {
      if (event is XmlStartElementEvent &&
          !event.isSelfClosing &&
          ++depth > 32) {
        throw invalidListing;
      }
      if (event is XmlEndElementEvent) depth--;
    }
    final root = XmlDocument.parse(body).rootElement;
    if (root.name.local != 'multistatus' ||
        root.name.namespaceUri != 'DAV:' ||
        root.dav('error').isNotEmpty) {
      throw invalidListing;
    }
    final result = <String, DavEntry>{};
    final parent = davSegments(directory);
    var self = false;
    for (final resource in root.dav('response')) {
      final href = resource.dav('href').single.innerText.trim();
      checkDavPath(href);
      if (href.isEmpty || href.startsWith('//')) throw invalidListing;
      final url = directory.resolve(href);
      if (url.origin != directory.origin ||
          url.userInfo.isNotEmpty ||
          url.hasQuery ||
          url.hasFragment) {
        throw invalidListing;
      }
      final path = davSegments(url);
      if (path.length < parent.length ||
          path.length > parent.length + (children ? 1 : 0)) {
        throw invalidListing;
      }
      for (var i = 0; i < parent.length; i++) {
        if (path[i] != parent[i]) throw invalidListing;
      }
      if (resource.dav('status').isNotEmpty && resource.status != 200) {
        throw invalidListing;
      }
      bool? folder;
      String? tag;
      int? length;
      for (final group in resource.dav('propstat')) {
        final status = group.status;
        final props = group.dav('prop').single;
        if (status != 200) {
          if (status == 404 && props.dav('resourcetype').isEmpty) continue;
          throw invalidListing;
        }
        for (final types in props.dav('resourcetype')) {
          if (folder != null) throw invalidListing;
          folder = types.dav('collection').isNotEmpty;
        }
        for (final etag in props.dav('getetag')) {
          tag = strongTag(etag.innerText);
        }
        for (final size in props.dav('getcontentlength')) {
          length = int.tryParse(size.innerText.trim());
        }
      }
      if (folder == null) throw invalidListing;
      if (path.length == parent.length) {
        if (self || !folder) throw invalidListing;
        self = true;
      } else {
        final name = path.last;
        if (result.containsKey(name)) throw invalidListing;
        result[name] = (folder: folder, tag: tag, length: length);
      }
    }
    if (!self || result.length >= 749) throw invalidListing;
    return result;
  } on S3Error {
    rethrow;
  } catch (_) {
    throw invalidListing;
  }
}
