import { describe, expect, it } from '@ohos/hypium';
import {
  buildEditorSignature,
  endDateAfterReschedule,
  normalizeIdList
} from '../main/ets/data/TaskEditorLogic';
import { scheduleToolLabel } from '../main/ets/data/TaskScheduleDraft';

export default function taskEditorLogicTest() {
  describe('TaskEditorLogic', () => {
    it('buildsStableFieldSignature', 0, () => {
      expect(buildEditorSignature(['a', 'b'])).assertEqual('a\u0001b');
      expect(buildEditorSignature(['a', 'b'])).assertEqual(buildEditorSignature(['a', 'b']));
    });

    it('normalizes legacy dates before showing the tool value', 0, () => {
      expect(scheduleToolLabel('2026-02-31', '13:00', '', '', false, '2026-11-17')).assertEqual('13:00');
      expect(scheduleToolLabel('2026-11-18', '13:00', 'invalid', '', false, '2026-11-17'))
        .assertEqual('明天, 13:00');
    });

    it('keepsTheExistingEndDateWhenClearingTheStart', 0, () => {
      expect(endDateAfterReschedule('2026-11-17', '2026-11-19', '')).assertEqual('2026-11-19');
    });

    it('normalizesTagIds', 0, () => {
      expect(normalizeIdList(['a', '', 'b', 'a']).join(',')).assertEqual('a,b');
    });
  });
}
