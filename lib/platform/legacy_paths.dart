// Only the foreground engine resolves old sandbox paths. The native host
// supplies its own private recovery directory and the system database paths.
// Never substitute a guessed directory if the method channel is unavailable.
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../data/backup/legacy_upgrade.dart';

/// Resolve the platform's native database and app-private recovery directory.
Future<LegacyUpgrade> nativeUpgradePaths(
  String destination, {
  MethodChannel channel = const MethodChannel('qinghui/native_surfaces'),
}) async {
  final paths = await channel.invokeListMethod<String>('nativeUpgradePaths');
  if (paths == null ||
      paths.length < 2 ||
      paths.any((path) => !p.isAbsolute(path)) ||
      paths.skip(1).any((path) => p.basename(path) != 'qinghui_tasks.db')) {
    throw StateError('Native upgrade locations unavailable');
  }
  return LegacyUpgrade(
    sources: paths.sublist(1),
    destination: destination,
    vault: paths.first,
  );
}
