import { describe, expect, it } from '@ohos/hypium';
import {
  ExternalCalendarEvent,
  ExternalCalendarSubscription,
  ExternalEventJson,
  ExternalEventWindow,
  ExternalSubscriptionForm
} from '../main/ets/data/ExternalCalendarModels';
import {
  buildExternalAgenda,
  externalCacheShouldClear,
  externalCacheWindowCovers,
  externalCalendarWindow,
  externalErrorCategory,
  externalErrorMessage,
  externalEventCountForDates,
  externalEventIdentity, externalEventRows,
  externalEventsForDate,
  externalEventsMissingFromCache,
  externalSubscriptionStatus,
  externalSubscriptionStatusLabel,
  externalSubscriptionErrorText,
  externalSubscriptionIdsToPrune,
  externalSubscriptionTypeLabel,
  externalEventStatusLabel,
  externalWindowIsBounded,
  ExternalErrorKind,
  ExternalSubscriptionStatus,
  filterExternalEventsToWindow,
  mapExternalCalendarEvents,
  mapExternalSubscriptions,
  removeExternalSubscription,
  sanitizeExternalServerText,
  upsertExternalSubscription,
  validateExternalSubscriptionForm
} from '../main/ets/data/ExternalCalendarLogic';
import {
  CalendarViewMode,
  calendarViewTaskCount
} from '../main/ets/data/CalendarViewLogic';
import { buildMatrixBoard } from '../main/ets/data/CalendarMatrixLogic';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';

function eventJson(
  id: string,
  startDate: string,
  endDate: string = startDate,
  startTime: string = '09:00',
  endTime: string = '10:00'
): ExternalEventJson {
  return {
    id: id,
    subscriptionId: 'sub-a',
    calendarId: 'cal-a',
    calendarName: '项目日历',
    calendarColor: '#336699',
    uid: `uid-${id}`,
    title: `日程 ${id}`,
    description: '',
    location: '会议室',
    startDate: startDate,
    endDate: endDate,
    startTime: startTime,
    endTime: endTime,
    allDay: false,
    timezone: 'Asia/Shanghai',
    status: 'confirmed',
    sourceName: '项目日历',
    recurring: false
  };
}

function sampleTasks(): Task[] {
  const today = new Task(
    'task-today',
    '今天任务',
    '',
    'inbox',
    'life',
    '2026-11-17',
    '09:00',
    TaskPriority.high
  );
  const week = new Task(
    'task-week',
    '本周任务',
    '',
    'work',
    'work',
    '2026-11-19',
    '14:00',
    TaskPriority.medium
  );
  return [today, week];
}

export default function externalCalendarLogicTest() {
  describe('ExternalCalendarLogic', () => {
    it('acceptsEmptyLegacyAndCurrentWindowsButRejectsMissingPayload', 0, () => {
      expect(externalEventRows({ events: null })?.length).assertEqual(0);
      expect(externalEventRows({ events: [] })?.length).assertEqual(0);
      expect(externalEventRows({}) === undefined).assertTrue();
      expect(externalEventRows(undefined) === undefined).assertTrue();
    });
    it('parsesDtoDeduplicatesBySourceAndSkipsMalformed', 0, () => {
      const duplicate = eventJson('evt-1', '2026-11-17');
      const otherSource: ExternalEventJson = eventJson('evt-1', '2026-11-17');
      otherSource.calendarId = 'cal-b';
      otherSource.calendarName = '家庭日历';
      const invalidDate = eventJson('evt-bad-date', '2026-13-50');
      const invalidTime = eventJson('evt-bad-time', '2026-11-18', '2026-11-18', '25:90', '26:00');
      const unnamed = eventJson('evt-unnamed', '2026-11-17');
      unnamed.title = '   ';
      const mapped = mapExternalCalendarEvents([
        duplicate,
        duplicate,
        otherSource,
        invalidDate,
        invalidTime,
        unnamed
      ]);
      expect(mapped.length).assertEqual(3);
      expect(mapped.filter((event: ExternalCalendarEvent) =>
        event.id === 'evt-1').length).assertEqual(2);
      expect(mapped.find((event: ExternalCalendarEvent) =>
        event.id === 'evt-unnamed')?.title).assertEqual('未命名日程');
      expect(externalEventIdentity(mapped[0]))
        .assertEqual('sub-a\u001fcal-a\u001fevt-1');
    });

    it('filtersWindowAndProjectsMultiDayAgenda', 0, () => {
      const timed = eventJson('timed', '2026-11-11');
      const allDay = eventJson('all-day', '2026-11-10', '2026-11-12', '', '');
      allDay.allDay = true;
      const outside = eventJson('outside', '2026-12-01');
      const events = mapExternalCalendarEvents([timed, allDay, outside]);
      const window = new ExternalEventWindow('2026-11-10', '2026-11-13');
      const scoped = filterExternalEventsToWindow(events, window);
      expect(scoped.length).assertEqual(2);
      expect(externalEventsForDate(scoped, '2026-11-11').length).assertEqual(2);
      expect(externalEventsForDate(scoped, '2026-11-12').length).assertEqual(1);
      expect(externalEventCountForDates(scoped, ['2026-11-10', '2026-11-11']))
        .assertEqual(3);
      const agenda = buildExternalAgenda(scoped, [
        '2026-11-10',
        '2026-11-11',
        '2026-11-12'
      ]);
      expect(agenda.totalEvents).assertEqual(4);
      expect(agenda.days[1].timedEvents.length).assertEqual(1);
      expect(agenda.days[1].timedEvents[0].startMinutes).assertEqual(540);
      expect(agenda.days[1].timedEvents[0].event.calendarColor).assertEqual('#336699');
      expect(agenda.days[0].allDayEvents.length).assertEqual(1);
      expect(externalEventsForDate(scoped, '2026-11-11')[0].calendarColor)
        .assertEqual('#336699');
    });

    it('validatesCrudFormsAndMaintainsImmutableList', 0, () => {
      const caldav = new ExternalSubscriptionForm(
        'caldav',
        '工作日历',
        'https://dav.example.com',
        '',
        '',
        '#336699',
        true
      );
      const createErrors = validateExternalSubscriptionForm(caldav, false);
      expect(createErrors.hasError()).assertTrue();
      expect(createErrors.username.length > 0).assertTrue();
      expect(createErrors.password).assertEqual('');
      caldav.username = 'owner';
      caldav.password = 'app-password';
      expect(validateExternalSubscriptionForm(caldav, false).hasError()).assertFalse();
      caldav.url = 'webcal://dav.example.com/feed';
      expect(validateExternalSubscriptionForm(caldav, false).url.length > 0).assertTrue();
      const edit = new ExternalSubscriptionForm(
        'ics',
        '公开日历',
        '',
        '',
        '',
        '#4FAF91',
        false
      );
      expect(validateExternalSubscriptionForm(edit, true).hasError()).assertFalse();

      const first = new ExternalCalendarSubscription(
        'sub-a',
        'ics',
        '项目',
        'https://example.com/a.ics',
        '',
        '#5479D4',
        true,
        'ok',
        '',
        '2026-11-17T01:00:00Z'
      );
      const updated = first.clone();
      updated.name = '项目（新）';
      const merged = upsertExternalSubscription([first], updated);
      expect(merged.length).assertEqual(1);
      expect(merged[0].name).assertEqual('项目（新）');
      expect(removeExternalSubscription(merged, 'sub-a').length).assertEqual(0);
      expect(externalSubscriptionStatus(updated)).assertEqual(ExternalSubscriptionStatus.ok);
      expect(externalSubscriptionStatusLabel(updated)).assertEqual('同步正常');
      expect(externalSubscriptionTypeLabel(updated)).assertEqual('ICS / WebCal');
      updated.enabled = false;
      expect(externalSubscriptionStatus(updated)).assertEqual(ExternalSubscriptionStatus.disabled);
      expect(externalSubscriptionStatusLabel(updated)).assertEqual('已停用');
    });

    it('boundsWindowsAndMapsActionableErrors', 0, () => {
      const month = externalCalendarWindow(
        CalendarViewMode.month,
        '2026-11-17',
        '2026-11'
      );
      expect(month.from).assertEqual('2026-11-01');
      expect(month.to).assertEqual('2026-11-30');
      expect(externalWindowIsBounded(month)).assertTrue();
      const week = externalCalendarWindow(
        CalendarViewMode.week,
        '2026-11-17',
        '2026-11'
      );
      expect(week.from).assertEqual('2026-11-16');
      expect(week.to).assertEqual('2026-11-22');
      const list = externalCalendarWindow(
        CalendarViewMode.list,
        '2026-11-17',
        '2026-11'
      );
      expect(list.from).assertEqual('2026-11-17');
      expect(list.to).assertEqual('2026-11-23');
      const year = externalCalendarWindow(CalendarViewMode.year, '2026-11-17', '2026-11');
      expect(year.from).assertEqual('2026-01-01');
      expect(year.to).assertEqual('2026-12-31');
      expect(externalWindowIsBounded(year)).assertTrue();
      expect(externalWindowIsBounded(new ExternalEventWindow('2010-01-01', '2026-01-01')))
        .assertFalse();
      expect(externalCacheWindowCovers(
        '2026-11-01',
        '2026-11-30',
        '2026-11-10',
        '2026-11-12'
      )).assertTrue();
      expect(externalCacheWindowCovers(
        '2026-11-10',
        '2026-11-12',
        '2026-11-01',
        '2026-11-30'
      )).assertFalse();
      expect(externalCacheShouldClear('workspace-a', 'workspace-b')).assertTrue();
      expect(externalCacheShouldClear('workspace-a', 'workspace-a')).assertFalse();
      expect(externalErrorCategory(401, '')).assertEqual(ExternalErrorKind.unauthorized);
      expect(externalErrorCategory(502, 'UPSTREAM')).assertEqual(ExternalErrorKind.upstream);
      expect(externalErrorCategory(429, 'RATE_LIMITED')).assertEqual(ExternalErrorKind.rateLimited);
      expect(externalErrorMessage(ExternalErrorKind.network, '读取订阅').indexOf('旧缓存')).assertLarger(0);
      expect(externalEventStatusLabel('confirmed')).assertEqual('已确认');
      expect(externalSubscriptionErrorText(
        'Get "http://127.0.0.1:9/feed.ics": dial tcp 127.0.0.1:9: connect: connection refused'
      ).indexOf('无法连接订阅地址')).assertEqual(0);
      expect(externalSubscriptionErrorText('401 Unauthorized'))
        .assertEqual('订阅账号验证失败，请检查用户名或应用专用密码。');
      const sanitized = sanitizeExternalServerText(
        'GET https://user:pass@example.com/secret password=abc Bearer token-value'
      );
      expect(sanitized.indexOf('https://')).assertEqual(-1);
      expect(sanitized.indexOf('token-value')).assertEqual(-1);
    });

    it('neverFeedsExternalEventsIntoTaskStatistics', 0, () => {
      const tasks = sampleTasks();
      const beforeCount = calendarViewTaskCount(
        tasks,
        CalendarViewMode.month,
        '2026-11-17',
        '2026-11'
      );
      const beforeMatrix = buildMatrixBoard(tasks, '2026-11-17', 'all').totalTasks;
      const external = mapExternalCalendarEvents([
        eventJson('ext-1', '2026-11-17'),
        eventJson('ext-2', '2026-11-19')
      ]);
      const afterCount = calendarViewTaskCount(
        tasks,
        CalendarViewMode.month,
        '2026-11-17',
        '2026-11'
      );
      const afterMatrix = buildMatrixBoard(tasks, '2026-11-17', 'all').totalTasks;
      expect(external.length).assertEqual(2);
      expect(afterCount).assertEqual(beforeCount);
      expect(afterMatrix).assertEqual(beforeMatrix);
      expect(tasks.some((task: Task) => task.id === 'ext-1')).assertFalse();
    });

    it('capsLargeResponsesAndComputesCacheDiff', 0, () => {
      const rows: ExternalEventJson[] = [];
      for (let index = 0; index < 5005; index += 1) {
        rows.push(eventJson(`bulk-${index}`, '2026-11-17'));
      }
      const mapped = mapExternalCalendarEvents(rows);
      expect(mapped.length).assertEqual(5000);
      const cached = mapped.slice(0, 3);
      const missing = externalEventsMissingFromCache(cached, mapped.slice(1, 3));
      expect(missing.length).assertEqual(1);
      expect(missing[0].id).assertEqual('bulk-0');
      const subscriptions = mapExternalSubscriptions([
        {
          id: 'sub-1',
          kind: 'caldav',
          name: '工作',
          color: '#336699',
          enabled: true,
          status: 'ok',
          calendars: [
            { id: 'cal-1', name: '会议', color: '#336699', enabled: true, readOnly: true },
            { id: 'cal-1', name: '重复', color: '#336699', enabled: false, readOnly: true }
          ]
        },
        { id: '', name: '无效' }
      ]);
      expect(subscriptions.length).assertEqual(1);
      expect(subscriptions[0].calendars.length).assertEqual(1);
      expect(subscriptions[0].kind).assertEqual('caldav');
    });

    it('prunesCacheOnlyForSubscriptionsRemovedByServer', 0, () => {
      expect(
        externalSubscriptionIdsToPrune(['sub-a', 'sub-b', 'sub-b', ''], ['sub-b', 'sub-c']).join(',')
      ).assertEqual('sub-a');
      expect(externalSubscriptionIdsToPrune(['sub-a'], ['sub-a']).length).assertEqual(0);
      expect(externalSubscriptionIdsToPrune([], ['sub-a']).length).assertEqual(0);
    });
  });
}
