import { describe, expect, it } from '@ohos/hypium';
import { AgentTimeFormat } from '../main/ets/agent/AgentTimeFormat';

export default function agentSessionTimeTest() {
  describe('AgentTimeFormat', () => {
    const now = new Date(2026, 11, 8, 12, 0, 0).getTime();

    it('returnsUnknownForMissingTimestamp', 0, () => {
      expect(AgentTimeFormat.relative(0, now)).assertEqual('未知时间');
      expect(AgentTimeFormat.relative(-1, now)).assertEqual('未知时间');
      expect(AgentTimeFormat.relative(-60000, now)).assertEqual('未知时间');
    });

    it('showsJustNowUpToTheFirstMinute', 0, () => {
      expect(AgentTimeFormat.relative(now, now)).assertEqual('刚刚');
      expect(AgentTimeFormat.relative(now - 1000, now)).assertEqual('刚刚');
      expect(AgentTimeFormat.relative(now - 59999, now)).assertEqual('刚刚');
      expect(AgentTimeFormat.relative(now - 60000, now)).assertEqual('刚刚');
    });

    it('treatsFutureAsJustNow', 0, () => {
      expect(AgentTimeFormat.relative(now + 1000, now)).assertEqual('刚刚');
      expect(AgentTimeFormat.relative(now + 3600000, now)).assertEqual('刚刚');
    });

    it('showsMinutesUnderOneHour', 0, () => {
      expect(AgentTimeFormat.relative(now - 61000, now)).assertEqual('1 分钟前');
      expect(AgentTimeFormat.relative(now - 25 * 60000, now)).assertEqual('25 分钟前');
      expect(AgentTimeFormat.relative(now - 59 * 60000 - 59000, now)).assertEqual('59 分钟前');
    });

    it('showsCalendarDateFromOneHourOn', 0, () => {
      expect(AgentTimeFormat.relative(now - 60 * 60000, now)).assertEqual('2026年12月8日');
      expect(AgentTimeFormat.relative(now - 2 * 24 * 60 * 60000, now)).assertEqual('2026年12月6日');
    });

    it('formatsAcrossDayAndYearBoundaries', 0, () => {
      const newYear = new Date(2026, 0, 1, 0, 30, 0).getTime();
      const previousYear = new Date(2025, 11, 31, 23, 0, 0).getTime();
      expect(AgentTimeFormat.relative(previousYear, newYear)).assertEqual('2025年12月31日');
    });
  });
}
