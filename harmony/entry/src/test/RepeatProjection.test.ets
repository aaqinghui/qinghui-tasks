import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskPriority } from '../main/ets/data/TaskModels';
import {
  buildRepeatConfig,
  repeatOccurrence,
  repeatOccurrences,
  repeatRuleLabel,
  syncRepeatDateAnchor,
  withRepeatInstanceCompleted,
  withRepeatInstanceEdits,
  withRepeatInstanceSkipped
} from '../main/ets/data/RepeatProjection';

function repeatingTask(
  id: string,
  title: string,
  baseDate: string,
  config: string
): Task {
  const item = new Task(id, title, '', 'inbox', 'life', baseDate, '', TaskPriority.high);
  item.repeatJson = config;
  item.updatedAt = 1000;
  return item;
}

function dates(tasks: Task[]): string {
  return tasks.map((task: Task) => task.scheduleDate).join(',');
}

export default function repeatProjectionTest() {
  describe('RepeatProjection', () => {
    it('projects deadlines from the original date and clears one instance', 0, () => {
      const series = repeatingTask('series', '系列', '2026-11-02',
        '{"enabled":true,"type":"daily","instances":{"2026-11-03":{"date":"2026-11-08"}}}');
      series.deadlineDate = '2026-11-04';
      const occurrence = repeatOccurrence(series, '2026-11-03') as Task;
      expect(occurrence.scheduleDate).assertEqual('2026-11-08');
      expect(occurrence.deadlineDate).assertEqual('2026-11-05');
      occurrence.deadlineDate = '';
      const updated = withRepeatInstanceEdits(series, '2026-11-03', occurrence, 2000);
      expect(updated.repeatJson.includes('"deadlineDate":null')).assertTrue();
      expect((repeatOccurrence(updated, '2026-11-03') as Task).deadlineDate).assertEqual('');
      expect((repeatOccurrence(updated, '2026-11-04') as Task).deadlineDate).assertEqual('2026-11-06');
    });

    it('projectsEveryTwoWeeksOnMonday', 0, () => {
      const series = repeatingTask(
        'weekly',
        '周会',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 2, [1], 1, 'never', '', 1)
      );
      const projected = repeatOccurrences(series, '2026-10-26', '2026-12-07');
      expect(dates(projected)).assertEqual('2026-11-02,2026-11-16,2026-11-30');
      expect(projected[1].repeatSeriesId).assertEqual('weekly');
      expect(projected[1].repeatInstanceDate).assertEqual('2026-11-16');
    });

    it('clampsMonthlyDay31ToShortMonthEnd', 0, () => {
      const series = repeatingTask(
        'monthly',
        '月末复盘',
        '2026-01-31',
        buildRepeatConfig('monthly', '2026-01-31', 1, [], 31, 'never', '', 1)
      );
      const projected = repeatOccurrences(series, '2026-01-01', '2026-04-30');
      expect(dates(projected)).assertEqual(
        '2026-01-31,2026-02-28,2026-03-31,2026-04-30'
      );
    });

    it('projectsLeapDayOnlyInLeapYears', 0, () => {
      const series = repeatingTask(
        'leap',
        '闰日检查',
        '2024-02-29',
        buildRepeatConfig('yearly', '2024-02-29', 1, [], 29, 'never', '', 1)
      );
      expect(dates(repeatOccurrences(series, '2025-01-01', '2027-12-31'))).assertEqual('');
      expect(dates(repeatOccurrences(series, '2028-01-01', '2028-12-31'))).assertEqual('2028-02-29');
    });

    it('honorsEndCount', 0, () => {
      const series = repeatingTask(
        'count',
        '三次练习',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 1, [1], 1, 'count', '', 3)
      );
      expect(dates(repeatOccurrences(series, '2026-11-01', '2026-12-31'))).assertEqual(
        '2026-11-02,2026-11-09,2026-11-16'
      );
    });

    it('honorsEndDate', 0, () => {
      const series = repeatingTask(
        'end-date',
        '限期练习',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 1, [1], 1, 'date', '2026-11-16', 1)
      );
      expect(dates(repeatOccurrences(series, '2026-11-01', '2026-12-31'))).assertEqual(
        '2026-11-02,2026-11-09,2026-11-16'
      );
    });

    it('skipsOneExcludedOccurrence', 0, () => {
      const series = repeatingTask(
        'skip',
        '跳过一次',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 1, [1], 1, 'never', '', 1)
      );
      const skipped = withRepeatInstanceSkipped(series, '2026-11-09', 2000);
      expect(dates(repeatOccurrences(skipped, '2026-11-01', '2026-11-30'))).assertEqual(
        '2026-11-02,2026-11-16,2026-11-23,2026-11-30'
      );
    });

    it('appliesInstanceDateAndCompletionOverrides', 0, () => {
      const series = repeatingTask(
        'override',
        '单次改期',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 1, [1], 1, 'never', '', 1)
      );
      const moved = withRepeatInstanceEdits(
        series,
        '2026-11-09',
        repeatingTask('occurrence', '改到周二', '2026-11-10', ''),
        2000
      );
      const completed = withRepeatInstanceCompleted(moved, '2026-11-09', true, 3000);
      const projected = repeatOccurrences(completed, '2026-11-01', '2026-11-30');
      expect(projected[1].title).assertEqual('改到周二');
      expect(projected[1].scheduleDate).assertEqual('2026-11-10');
      expect(projected[1].completed).assertTrue();
      const single = repeatOccurrence(completed, '2026-11-09');
      expect(single === undefined).assertFalse();
    });

    it('projectsDailyIntervalAcrossMonthBoundary', 0, () => {
      const series = repeatingTask(
        'daily',
        '隔日整理',
        '2026-01-30',
        buildRepeatConfig('daily', '2026-01-30', 2, [], 1, 'never', '', 1)
      );
      expect(dates(repeatOccurrences(series, '2026-01-30', '2026-02-05'))).assertEqual(
        '2026-01-30,2026-02-01,2026-02-03,2026-02-05'
      );
    });

    it('projectsEverySecondYearAndKeepsLeapDay', 0, () => {
      const series = repeatingTask(
        'yearly-interval',
        '双年检查',
        '2024-02-29',
        buildRepeatConfig('yearly', '2024-02-29', 2, [], 29, 'never', '', 1)
      );
      expect(dates(repeatOccurrences(series, '2025-01-01', '2029-12-31'))).assertEqual(
        '2028-02-29'
      );
    });

    it('projectsLunarBirthdayEveryYear', 0, () => {
      const series = repeatingTask(
        'lunar-birthday',
        '农历生日',
        '2026-12-13',
        buildRepeatConfig('yearly_lunar', '2026-12-13', 1, [], 1, 'never', '', 1)
      );
      expect(dates(repeatOccurrences(series, '2026-01-01', '2030-12-31'))).assertEqual(
        '2026-12-13,2027-12-02,2028-12-20,2029-12-09,2030-11-29'
      );
      expect(repeatRuleLabel(series.repeatJson)).assertEqual('每年农历十一月初五');
    });

    it('projectsLunarIntervalAndEndCount', 0, () => {
      const series = repeatingTask(
        'lunar-interval',
        '双年农历',
        '2026-12-13',
        buildRepeatConfig('yearly_lunar', '2026-12-13', 2, [], 1, 'count', '', 2)
      );
      expect(dates(repeatOccurrences(series, '2026-01-01', '2030-12-31'))).assertEqual(
        '2026-12-13,2028-12-20'
      );
    });

    it('rejectsInvalidLunarRuleAndClearsLunarKeysWhenSwitchingType', 0, () => {
      const invalid = repeatingTask(
        'invalid-lunar',
        '无效农历',
        '2026-12-13',
        '{"enabled":true,"type":"yearly_lunar","interval":1,"lunarMonth":13,"lunarDay":5,"endType":"never"}'
      );
      expect(repeatOccurrences(invalid, '2026-01-01', '2030-12-31').length).assertEqual(0);

      const lunar = buildRepeatConfig('yearly_lunar', '2026-12-13', 1, [], 1, 'never', '', 1);
      const monthly = buildRepeatConfig('monthly', '2026-12-13', 1, [], 13, 'never', '', 1, false, lunar);
      expect(monthly.includes('lunarMonth')).assertFalse();
      expect(monthly.includes('lunarDay')).assertFalse();
      expect(monthly.includes('lunarLeap')).assertFalse();
    });

    it('syncsYearlyLunarAnchorWhenDateChanges', 0, () => {
      const raw = buildRepeatConfig('yearly_lunar', '2026-12-13', 1, [], 1, 'never', '', 1);
      const synced = syncRepeatDateAnchor(raw, '2027-01-15');
      expect(synced.includes('"lunarMonth":12')).assertTrue();
      expect(synced.includes('"lunarDay":8')).assertTrue();
      expect(synced.includes('"months"')).assertFalse();
    });

    it('fallsBackFromLeapMonthToRegularMonth', 0, () => {
      const series = repeatingTask(
        'lunar-leap',
        '闰月生日',
        '2025-07-25',
        buildRepeatConfig('yearly_lunar', '2025-07-25', 1, [], 1, 'never', '', 1)
      );
      expect(dates(repeatOccurrences(series, '2026-01-01', '2026-12-31'))).assertEqual('2026-07-14');
      expect(dates(repeatOccurrences(series, '2036-01-01', '2036-12-31'))).assertEqual('2036-07-23');
      expect(repeatRuleLabel(series.repeatJson)).assertEqual('每年农历闰六月初一');
    });

    it('preservesInstanceOverridesWhenEditingRule', 0, () => {
      const series = repeatingTask(
        'preserve',
        '保留单次状态',
        '2026-11-02',
        buildRepeatConfig('weekly', '2026-11-02', 1, [1], 1, 'never', '', 1)
      );
      const edited = withRepeatInstanceEdits(
        series,
        '2026-11-09',
        repeatingTask('occurrence', '单次标题', '2026-11-09', ''),
        2000
      );
      const changedRule = buildRepeatConfig(
        'weekly',
        '2026-11-02',
        1,
        [1],
        1,
        'count',
        '',
        5,
        true,
        edited.repeatJson
      );
      const projected = repeatOccurrences(
        repeatingTask('preserve', '保留单次状态', '2026-11-02', changedRule),
        '2026-11-01',
        '2026-11-30'
      );
      expect(projected[1].title).assertEqual('单次标题');
      expect(projected.length).assertEqual(5);
    });
  });
}
