// Matrix files share only the authenticated transports. Their directories
// cannot enter task-slot discovery, legacy migration, or habit authorization.
// Validate each writer before it is turned into a relative URL.
import 'file_store.dart';
import 'matrix_exchange.dart';
import 's3_versioned_store.dart';
import 's3_wire.dart';
import 'webdav_wire.dart';

class MatrixTransport implements MatrixFiles {
  MatrixTransport(this.location, this.store, this.guard);
  final FileLocation location;
  final FileStore store;
  final void Function() guard;
  static const folder = 'matrix-rules/v1';
  String get prefix => '${(location as S3Config).key}.sync/$folder/devices/';
  S3Wire get s3 => switch (store) {
    VersionedS3Store v => v.wire,
    S3Wire w => w,
    _ => throw const S3Error('当前存储不支持矩阵同步'),
  };
  String _key(String id) {
    if (!s3Uuid.hasMatch(id)) throw const S3Error('矩阵设备标识无效');
    return '$id.json';
  }

  @override
  Future<List<String>> list() async {
    guard();
    if (store case WebDavWire dav) {
      final names = await dav.groupListing(folder, guard);
      return [
        for (final key in names)
          key.substring('devices/'.length, key.length - 5),
      ];
    }
    final names = await s3.listSlots(prefix);
    return [
      for (final key in names) key.substring(prefix.length, key.length - 5),
    ];
  }

  @override
  Future<String?> read(String id) {
    guard();
    final key = _key(id);
    if (store case WebDavWire dav) {
      return dav.readGroup(folder, 'devices/$key', guard);
    }
    return s3.read('$prefix$key');
  }

  @override
  Future<void> put(String id, String data) {
    guard();
    final key = _key(id);
    if (store case WebDavWire dav) {
      return dav.writeGroup(folder, 'devices/$key', data, guard);
    }
    return s3.put('$prefix$key', data);
  }
}
