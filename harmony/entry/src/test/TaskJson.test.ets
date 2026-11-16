import { describe, expect, it } from '@ohos/hypium';
import {
  ChecklistItem,
  decodeChecklistItems,
  decodeReminderTimes,
  encodeChecklistItems,
  withReminderTime,
  withoutReminderTime
} from '../main/ets/data/TaskJson';

export default function taskJsonTest() {
  describe('TaskJson', () => {
    it('roundTripsChecklistItems', 0, () => {
      const encoded = encodeChecklistItems([
        new ChecklistItem('one', '列出页面与接口', true),
        new ChecklistItem('two', '补充设备截图', false)
      ]);
      const decoded = decodeChecklistItems(encoded);
      expect(decoded.length).assertEqual(2);
      expect(decoded[0].title).assertEqual('列出页面与接口');
      expect(decoded[0].completed).assertTrue();
    });

    it('rejectsMalformedJson', 0, () => {
      expect(decodeChecklistItems('{bad').length).assertEqual(0);
      expect(decodeReminderTimes('{bad').length).assertEqual(0);
    });

    it('managesMultipleReminderTimes', 0, () => {
      let raw = withReminderTime('', '09:30');
      raw = withReminderTime(raw, '08:00');
      expect(decodeReminderTimes(raw).join(',')).assertEqual('08:00,09:30');
      raw = withoutReminderTime(raw, '08:00');
      expect(decodeReminderTimes(raw).join(',')).assertEqual('09:30');
    });
  });
}
