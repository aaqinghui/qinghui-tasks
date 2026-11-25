import { describe, expect, it } from '@ohos/hypium';
import {
  buildEditorSignature,
  editorDateLabel,
  endDateAfterReschedule,
  normalizeIdList
} from '../main/ets/data/TaskEditorLogic';

export default function taskEditorLogicTest() {
  describe('TaskEditorLogic', () => {
    it('buildsStableFieldSignature', 0, () => {
      expect(buildEditorSignature(['a', 'b'])).assertEqual('a\u0001b');
      expect(buildEditorSignature(['a', 'b'])).assertEqual(buildEditorSignature(['a', 'b']));
    });

    it('formatsCompactDatePills', 0, () => {
      expect(editorDateLabel('2026-11-17', '2026-11-17'))
        .assertEqual('11月17日 星期二');
      expect(editorDateLabel('2026-11-18', '2026-11-17'))
        .assertEqual('11月18日 星期三');
      expect(editorDateLabel('', '2026-11-17')).assertEqual('设日期');
    });

    it('keepsTheExistingEndDateWhenClearingTheStart', 0, () => {
      expect(endDateAfterReschedule('2026-11-17', '2026-11-19', '')).assertEqual('2026-11-19');
    });

    it('normalizesTagIds', 0, () => {
      expect(normalizeIdList(['a', '', 'b', 'a']).join(',')).assertEqual('a,b');
    });
  });
}
