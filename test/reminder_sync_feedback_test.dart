import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/reminder_sync_feedback.dart';

void main() {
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
      isEmpty,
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
