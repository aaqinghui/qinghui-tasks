// Only the selected lease determines the displayed task destination.
// Probe and editor messages never stand in for completed transfers.
// The profile name is independent of credentials and the selected target.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/nickname_repository.dart';
import 'task_controller.dart';
import 'sync_controller.dart';
import 's3_controller.dart';

final nicknameProvider = NotifierProvider<NicknameController, String>(
  NicknameController.new,
);

class NicknameController extends Notifier<String> {
  @override
  String build() {
    final repo = ref.watch(taskRepositoryProvider);
    final db = repo.ledger.db;
    var changed = false;
    final updates = db.updatesSync.listen((e) {
      if (e.tableName == 'sync_local_state') changed = true;
    });
    final commits = db.commits.listen((_) {
      if (!changed) return;
      changed = false;
      scheduleMicrotask(() {
        if (ref.mounted) state = NicknameRepository(repo).value ?? '';
      });
    });
    ref.onDispose(() {
      updates.cancel();
      commits.cancel();
    });
    return NicknameRepository(repo).value ?? '';
  }

  void save(String input) {
    final names = NicknameRepository(ref.read(taskRepositoryProvider));
    names.edit(input);
    state = names.value ?? '';
  }
}

typedef ProfileStatus = ({
  bool on,
  bool pending,
  bool failed,
  String? conflict,
});
final profileStatusProvider =
    NotifierProvider<ProfileStatusController, ProfileStatus>(
      ProfileStatusController.new,
    );

class ProfileStatusController extends Notifier<ProfileStatus> {
  @override
  ProfileStatus build() {
    final ledger = ref.watch(taskRepositoryProvider).ledger;
    final source = ref.watch(syncDestinationProvider).lease.source;
    ProfileStatus read() => (
      on: ledger.get(source, 'nick.grant') != null,
      pending:
          ledger.get(source, 'nick.pending') != null ||
          ledger.get(source, 'nick.flight') != null,
      failed: ledger.get(source, 'nick.issue') != null,
      conflict: ledger.get(source, 'nick.conflict'),
    );
    var changed = false, disposed = false;
    final updates = ledger.db.updatesSync.listen((e) {
      if (e.tableName == 'sync_local_state') changed = true;
    });
    final commits = ledger.db.commits.listen((_) {
      if (changed) {
        scheduleMicrotask(() {
          if (!disposed && ref.mounted) state = read();
        });
      }
      changed = false;
    });
    ref.onDispose(() {
      disposed = true;
      updates.cancel();
      commits.cancel();
    });
    return read();
  }
}

const syncNames = {'http': '清辉服务器', 'webdav': 'WebDAV', 's3': 'S3'};
final syncOverviewProvider = Provider((ref) {
  final dest = ref.watch(syncDestinationProvider);
  final http = ref.watch(syncControllerProvider);
  final s3 = ref.watch(s3ControllerProvider),
      dav = ref.watch(webDavControllerProvider);
  final channel = dest.lease.channel;
  final file = channel == 'webdav'
      ? dav
      : channel == 's3'
      ? s3
      : null;
  final hasIdentity = channel == 'http'
      ? http.authenticated &&
            dest.lease.source ==
                ref.read(taskRepositoryProvider).ledger.httpSource
      : file != null && file.config?.source == dest.lease.source;
  final active = hasIdentity && dest.phase == 'active';
  final busy = file?.transferring ?? (channel == 'http' && http.syncing);
  final failed =
      file?.transferError ?? (channel == 'http' && http.error.isNotEmpty);
  final conflicts =
      file?.conflicts.length ?? (channel == 'http' ? http.conflicts.length : 0);
  final date = file == null
      ? http.syncState.lastSyncAt?.toLocal()
      : file.last == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(file.last!);
  final profile = ref.watch(profileStatusProvider);
  final name = syncNames[channel];
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final time = date == null
      ? ''
      : '${date.year != now.year ? "${date.year}年" : ""}${date.year == now.year && date.month == now.month && date.day == now.day ? "" : "${date.month}月${date.day}日 "}${two(date.hour)}:${two(date.minute)}';
  final status = busy
      ? '同步中…'
      : dest.phase == 'installing'
      ? '待核对'
      : !hasIdentity
      ? '需连接'
      : !active
      ? '已暂停'
      : conflicts > 0
      ? '$conflicts 项冲突'
      : profile.conflict != null
      ? '昵称待核对'
      : profile.failed
      ? '昵称同步失败'
      : failed
      ? '同步失败'
      : profile.pending
      ? '待同步'
      : time.isEmpty
      ? '尚未同步'
      : '$time 已同步';
  return (
    channel: channel,
    active: active,
    busy: busy,
    failed: failed,
    conflicts: conflicts,
    last: time,
    status: status,
    summary: name == null ? '仅存本机' : '$name · $status',
  );
});
