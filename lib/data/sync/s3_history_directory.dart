// Content-addressed text directories keep per-version lifetimes out of the
// 25 MiB business snapshot. Directories contain IDs and block digests only.
// All leaf objects still live under the originating writer's namespace.
part of 'file_sync_service.dart';

/// Compare/publish the wire representation, without the hydrated page list.
Json? _historyWire(Json? root) {
  if (root == null || root['textIndex'] == null) return root;
  return Map<String, dynamic>.of(root)..remove('textPages');
}

String _replicaReceipt(
  List<_Slot> slots,
  String writer,
  String binding,
  Json? own,
  String revision,
) {
  String proof(String device, String owner, Json? root) =>
      s3Hash(canonical([device, owner, _historyWire(root)]));
  final hashes = [
    for (final s in slots)
      if (s.device.writer != writer)
        proof(s.device.writer, s.device.binding, s.history),
    proof(writer, binding, own),
  ]..sort();
  return s3Hash(jsonEncode([revision, hashes]));
}

// One half identifies a fully synchronized replica. The other allows
// unchanged, independently addressable pages to survive a new local edit.
String _writerReceipt(String writer, String binding, Json? root, int epoch) =>
    s3Hash(canonical([writer, binding, _historyWire(root), epoch]));

String _indexId(String digest) => 'index-$digest';

const _directoryBytes = HistoryBundle.partBytes;

/// Directory blocks are ordinary immutable objects for staging and GC.
/// Even at 100k short versions the slot carries only a few dozen hashes.
Json _directory(List<Json> pages, Map<String, String> blocks) {
  if (pages.isEmpty) return {};
  checkS3(pages.length <= 100000);
  final result = <String, dynamic>{'textPages': pages};
  if (pages.length <= 128 && utf8.encode(jsonEncode(pages)).length <= 16384) {
    return result;
  }
  final hashes = <String>[];
  final entries = <String>[];
  var bytes = 2;
  void finish() {
    final data = '[${entries.join(',')}]';
    final id = s3Hash(data);
    hashes.add(id);
    blocks[_indexId(id)] = data;
    bytes = 2;
    entries.clear();
  }

  for (final page in pages) {
    final raw = jsonEncode(page);
    final length = utf8.encode(raw).length;
    checkS3(length + 2 <= _directoryBytes);
    if (bytes + length + 1 > _directoryBytes) finish();
    bytes += length + (entries.isEmpty ? 0 : 1);
    entries.add(raw);
  }
  if (entries.isNotEmpty) finish();
  result['textIndex'] = _partIds(hashes);
  return result;
}

/// Stage the whole directory before exposing any of it to GC. A failed
/// lookup must not make the remaining leaves appear unreferenced.
Future<bool> _hydrateDirectory(
  FileStore client,
  FileLocation c,
  _Slot slot,
  void Function() check,
) async {
  final root = slot.history!;
  if (!root.containsKey('textIndex')) return true;
  final hashes = _partIds(root['textIndex']);
  checkS3(
    hashes.isNotEmpty &&
        !root.containsKey('textPages') &&
        _partIds(root['text']).isEmpty,
  );
  final entries = <Json>[];
  for (final hash in hashes) {
    check();
    final raw = await client.read(
      _blockKey(c, slot.device.writer, _indexId(hash)),
    );
    check();
    if (raw == null ||
        raw.length > _directoryBytes ||
        utf8.encode(raw).length > _directoryBytes ||
        s3Hash(raw) != hash) {
      return false;
    }
    final decoded = jsonDecode(raw);
    checkS3(
      decoded is List &&
          decoded.isNotEmpty &&
          entries.length + decoded.length <= 100000,
    );
    entries.addAll((decoded as List).cast<Json>());
  }
  final groups = _textGroups({'textPages': entries, 'text': <String>[]});
  root['textPages'] = groups;
  return true;
}
