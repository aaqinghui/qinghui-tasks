/// Maps native reminder registration results to a user-facing warning.
String reminderSyncWarning(
  Map<String, dynamic> result, {
  required bool hasPlan,
}) {
  if (!hasPlan || result['unsupported'] == true) return '';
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
