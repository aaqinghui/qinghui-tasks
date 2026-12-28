import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/reminder_sync_feedback.dart';

void main() {
  test('R6 空计划仍提示取消失败，名额不足不能误报成功', () {
    expect(
      reminderSyncWarning(const {'cancelFailed': 1}, hasPlan: false),
      contains('仍会响'),
    );
    expect(
      reminderSyncWarning(const {'deferred': 2}, hasPlan: true),
      contains('2'),
    );
  });

  test('surfaces native reminder permission and registration failures', () {
    expect(
      reminderSyncWarning(const {
        'scheduled': 0,
        'notificationsAllowed': false,
      }, hasPlan: true),
      contains('通知权限'),
    );
    expect(
      reminderSyncWarning(const {
        'scheduled': 0,
        'error': 'persist_failed',
      }, hasPlan: true),
      contains('提醒登记失败'),
    );
    expect(
      reminderSyncWarning(const {'scheduled': 1, 'failed': 1}, hasPlan: true),
      contains('提醒登记失败'),
    );
    expect(
      reminderSyncWarning(const {
        'scheduled': 1,
        'exact': false,
      }, hasPlan: true),
      contains('精确提醒'),
    );
    expect(
      reminderSyncWarning(const {
        'scheduled': 0,
        'failed': true,
      }, hasPlan: false),
      contains('清理失败'),
    );
    expect(
      reminderSyncWarning(const {
        'scheduled': 0,
        'unsupported': true,
      }, hasPlan: true),
      isEmpty,
    );
  });
}
