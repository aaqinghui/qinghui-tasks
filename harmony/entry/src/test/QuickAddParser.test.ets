import { describe, expect, it } from '@ohos/hypium';
import { TaskPriority } from '../main/ets/data/TaskModels';
import { parseQuickAdd, quickAddDateLabel } from '../main/ets/data/QuickAddParser';

const TODAY: string = '2026-11-13';

export default function quickAddParserTest() {
  describe('QuickAddParser', () => {
    it('parsesRelativeDateChineseTimeAndTitle', 0, () => {
      const parsed = parseQuickAdd('明天下午三点交周报', TODAY);
      expect(parsed.title).assertEqual('交周报');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.time).assertEqual('15:00');
      expect(parsed.reminderTime).assertEqual('15:00');
    });

    it('usesEveningPeriodForTonight', 0, () => {
      const parsed = parseQuickAdd('今晚8点健身', TODAY);
      expect(parsed.title).assertEqual('健身');
      expect(parsed.dueDate).assertEqual('2026-11-13');
      expect(parsed.time).assertEqual('20:00');
    });

    it('parsesNextWeekdayAndClockTime', 0, () => {
      const parsed = parseQuickAdd('下周一10:00例会', TODAY);
      expect(parsed.title).assertEqual('例会');
      expect(parsed.dueDate).assertEqual('2026-11-16');
      expect(parsed.time).assertEqual('10:00');
    });

    it('extractsPriorityTagsAndProject', 0, () => {
      const parsed = parseQuickAdd('明天交周报 #工作 #周报 @公司 !高', TODAY);
      expect(parsed.title).assertEqual('交周报');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.priority).assertEqual(TaskPriority.high);
      expect(parsed.tagNames.join(',')).assertEqual('工作,周报');
      expect(parsed.projectName).assertEqual('公司');
    });

    it('subtractsAdvanceReminderFromDueTime', 0, () => {
      const parsed = parseQuickAdd('明天下午3点开会 提前30分钟', TODAY);
      expect(parsed.title).assertEqual('开会');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.time).assertEqual('15:00');
      expect(parsed.reminderTime).assertEqual('14:30');
      expect(parsed.advanceMinutes).assertEqual(30);
    });

    it('parsesExplicitYearAndMonthEnd', 0, () => {
      const explicit = parseQuickAdd('2027年1月2日年度复盘', TODAY);
      const monthEnd = parseQuickAdd('月底归档', TODAY);
      expect(explicit.dueDate).assertEqual('2027-01-02');
      expect(explicit.title).assertEqual('年度复盘');
      expect(monthEnd.dueDate).assertEqual('2026-11-30');
      expect(monthEnd.title).assertEqual('归档');
    });

    it('parsesNextMonthDate', 0, () => {
      const parsed = parseQuickAdd('下个月15号续费', TODAY);
      expect(parsed.dueDate).assertEqual('2026-12-15');
      expect(parsed.title).assertEqual('续费');
    });

    it('doesNotTreatOrdinaryNumbersAsTime', 0, () => {
      const parsed = parseQuickAdd('整理版本2的发布说明', TODAY);
      expect(parsed.title).assertEqual('整理版本2的发布说明');
      expect(parsed.dueDate).assertEqual('');
      expect(parsed.time).assertEqual('');
    });

    it('supportsWeekendsAndRelativeDays', 0, () => {
      const weekend = parseQuickAdd('周末整理房间', TODAY);
      const relative = parseQuickAdd('5天后提交材料', TODAY);
      expect(weekend.dueDate).assertEqual('2026-11-15');
      expect(relative.dueDate).assertEqual('2026-11-18');
      expect(weekend.title).assertEqual('整理房间');
    });

    it('parsesM4AuditExample', 0, () => {
      const parsed = parseQuickAdd('明天18:00整理本周项目计划 #本周 !高', TODAY);
      expect(parsed.title).assertEqual('整理本周项目计划');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.time).assertEqual('18:00');
      expect(parsed.reminderTime).assertEqual('18:00');
      expect(parsed.priority).assertEqual(TaskPriority.high);
      expect(parsed.tagNames.join(',')).assertEqual('本周');
    });

    it('parsesP1PriorityAndHalfPast', 0, () => {
      const parsed = parseQuickAdd('后天上午9点半评审 !p1', TODAY);
      expect(parsed.title).assertEqual('评审');
      expect(parsed.dueDate).assertEqual('2026-11-15');
      expect(parsed.time).assertEqual('09:30');
      expect(parsed.priority).assertEqual(TaskPriority.high);
    });

    it('parsesEveningMinutesProjectAndTag', 0, () => {
      const parsed = parseQuickAdd('今天晚上8点15分跑步 @生活 #健康', TODAY);
      expect(parsed.title).assertEqual('跑步');
      expect(parsed.dueDate).assertEqual('2026-11-13');
      expect(parsed.time).assertEqual('20:15');
      expect(parsed.projectName).assertEqual('生活');
      expect(parsed.tagNames.join(',')).assertEqual('健康');
    });

    it('parsesTomorrowAndClearAdvance', 0, () => {
      const parsed = parseQuickAdd('明天14:30客户沟通 提前2小时', TODAY);
      expect(parsed.title).assertEqual('客户沟通');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.time).assertEqual('14:30');
      expect(parsed.reminderTime).assertEqual('12:30');
      expect(parsed.advanceMinutes).assertEqual(120);
    });

    it('ignoresInvalidClockTime', 0, () => {
      const parsed = parseQuickAdd('明天25:00交付', TODAY);
      expect(parsed.title).assertEqual('交付');
      expect(parsed.dueDate).assertEqual('2026-11-14');
      expect(parsed.time).assertEqual('');
    });

    it('keepsHttpUrlWholeWithoutParsingMetadata', 0, () => {
      const url = 'http://127.0.0.1:18081/qh-share-m11.html';
      const parsed = parseQuickAdd(url, TODAY);
      expect(parsed.title).assertEqual(url);
      expect(parsed.dueDate).assertEqual('');
      expect(parsed.time).assertEqual('');
      expect(parsed.reminderTime).assertEqual('');
      expect(parsed.priority).assertEqual(TaskPriority.none);
      expect(parsed.tagNames.length).assertEqual(0);
      expect(parsed.projectName).assertEqual('');
    });

    it('formatsQuickAddDateLabels', 0, () => {
      expect(quickAddDateLabel('2026-11-13', TODAY)).assertEqual('今天');
      expect(quickAddDateLabel('2026-11-14', TODAY)).assertEqual('明天');
      expect(quickAddDateLabel('2026-11-30', TODAY)).assertEqual('11月30日');
    });
  });
}
