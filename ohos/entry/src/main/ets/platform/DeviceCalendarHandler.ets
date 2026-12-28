// Only read calendar instances after the user has selected their calendars.
// Before API 20 a third-party application cannot read other apps' calendars.
// All returned dates are epoch milliseconds; no account credentials are used.
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { calendarManager } from '@kit.CalendarKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { BinaryMessenger, MethodCall, MethodChannel, MethodResult } from '@ohos/flutter_ohos';

const permission: Permissions = 'ohos.permission.READ_WHOLE_CALENDAR';

export class DeviceCalendarHandler {
  private readonly context: common.UIAbilityContext;
  private readonly channel: MethodChannel;
  constructor(context: common.UIAbilityContext, messenger: BinaryMessenger) {
    this.context = context;
    this.channel = new MethodChannel(messenger, 'qinghui/device_calendars');
    this.channel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        this.invoke(call, result).catch(() => {
          result.error('calendar', '无法读取日历，请检查系统权限', null);
        });
      }
    });
  }

  private async invoke(call: MethodCall, result: MethodResult): Promise<void> {
    if (deviceInfo.sdkApiVersion < 20) {
      result.error('unsupported', '当前系统请使用日历文件导入', null);
      return;
    }
    const permissions = abilityAccessCtrl.createAtManager();
    if (call.method === 'request') {
      const response = await permissions.requestPermissionsFromUser(this.context, [permission]);
      result.success(response.authResults[0] === 0);
      return;
    }
    const granted = permissions.checkAccessTokenSync(this.context.applicationInfo.accessTokenId, permission) === 0;
    if (call.method === 'allowed') {
      result.success(granted);
      return;
    }
    if (!granted) {
      result.error('denied', '未授权读取日历', null);
      return;
    }
    const store = calendarManager.getCalendarManager(this.context);
    const calendars = await store.getAllCalendars();
    if (call.method === 'list') {
      const sources: Array<Map<string, string>> = [];
      for (const calendar of calendars) {
        const account = calendar.getAccount();
        const row = new Map<string, string>();
        row.set('id', calendar.id.toString());
        row.set('name', account.displayName ?? account.name);
        row.set('account', account.name);
        sources.push(row);
      }
      result.success(sources);
      return;
    }
    if (call.method !== 'events') {
      result.notImplemented();
      return;
    }
    const ids = call.argument('ids') as string[];
    const from = call.argument('from') as number;
    const to = call.argument('to') as number;
    const rows: Array<Map<string, string | boolean | number>> = [];
    for (const calendar of calendars) {
      if (!ids.includes(calendar.id.toString())) continue;
      const events = await calendar.queryEventInstances(from, to);
      for (const event of events) {
        if (rows.length >= 5000) {
          result.error('limit', '请缩小日历范围', null);
          return;
        }
        const row = new Map<string, string | boolean | number>();
        row.set('id', event.id?.toString() ?? event.identifier ?? '');
        row.set('calendar', calendar.id.toString());
        row.set('start', event.instanceStartTime ?? event.startTime);
        row.set('end', event.instanceEndTime ?? event.endTime);
        row.set('allDay', event.isAllDay ?? false);
        row.set('title', event.title ?? '');
        row.set('note', event.description ?? '');
        row.set('location', event.location?.location ?? '');
        rows.push(row);
      }
    }
    result.success(rows);
  }
}
