/// Maps native reminder registration results to a user-facing warning.
String reminderSyncWarning(
  Map<String, dynamic> result, {
  required bool hasPlan,
}) {
  if (result['habitUnsupported'] == true) return '当前系统桥接版本不支持习惯提醒，请升级';
  if ((result['cancelFailed'] as num? ?? 0) > 0 ||
      (result['unknown'] as num? ?? 0) > 0) {
    return '部分提醒未能确认取消，仍会响，请重试';
  }
  if (!hasPlan || result['unsupported'] == true) return '';
  final deferred = result['deferred'] as num? ?? 0;
  if (deferred > 0) {
    final first = result['firstDeferredAt'];
    final time = first is int
        ? DateTime.fromMillisecondsSinceEpoch(first)
        : null;
    return '有 $deferred 条提醒暂未排入${time == null ? '' : '，最近一条 ${time.month}/${time.day} ${time.hour}:${time.minute.toString().padLeft(2, '0')}'}';
  }
  if (result['notificationsAllowed'] == false) {
    return '未开启通知权限，任务提醒暂时无法显示';
  }
  final failed = result['failed'];
  final error = result['error'];
  if (failed == true ||
      (failed is num && failed > 0) ||
      (error is String && error.trim().isNotEmpty)) {
    return '提醒登记失败，请稍后重试';
  }
  if (result['exact'] == false) {
    return '系统未允许精确提醒，提醒时间可能略有延迟';
  }
  return '';
}
