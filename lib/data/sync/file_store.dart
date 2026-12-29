// File sync is independent of each provider's addressing and credentials.
// A file is absent only after a definitive lookup, never after an HTTP error.
// Implementations must build their own request paths from validated keys.
abstract interface class FileLocation {
  String get channel;
  String? get deltaSpace;
  String get storageSource;
  FileLocation withDelta(String space, String grant);
  String get format;
  String get service;
  String get source;
  String? get legacyKey;
  String slotKey(String writer);
  void checkKeyLength();
  Map<String, dynamic> toJson();
}

/// Only local, bounded ASCII components may enter the delta namespace.
List<String> deltaSegments(String path) {
  final parts = path.split('/');
  if (parts.length > 12 ||
      parts.any(
        (p) =>
            !RegExp(r'^[a-z0-9][a-z0-9.-]{0,155}$').hasMatch(p) ||
            p.contains('..'),
      )) {
    throw const FormatException('Invalid sync path');
  }
  return parts;
}

/// Paths are generated from validated identities, never from a server URL.
abstract interface class DeltaWire {
  Future<List<String>> deltaNames(String folder);
  Future<String?> deltaRead(String path);
  Future<void> deltaWrite(String path, String body, void Function() guard);
}

/// Minimal object operations used by the shared snapshot engine.
abstract interface class FileStore {
  Future<List<String>> list();
  Future<String?> read(String key);
  Future<void> put(String key, String data);
  Future<void> remove(String key);
  void close();
}

/// The transfer engine operates on logical slots. A versioned backend owns
/// discovery of archived objects and validation of its migration manifests.
abstract interface class VersionedStore implements FileStore {
  Future<void> open({bool confirmMigration = false});
  Future<void> probe();
  bool get upgraded;
}

/// WebDAV needs a verified directory and a bounded view before publishing.
abstract interface class DirectoryStore implements FileStore {
  bool get missing;
  String? get verifiedListing;
  void setGuard(void Function() guard);
  Future<void> initialize();
  Future<void> verify(String key, String? replacement);
  void accept(String key, String raw, int count);
  void bypassCache();
}
