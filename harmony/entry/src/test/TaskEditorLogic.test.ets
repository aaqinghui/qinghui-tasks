import { describe, expect, it } from '@ohos/hypium';
import {
  buildEditorSignature,
  editorDateLabel,
  normalizeIdList
} from '../main/ets/data/TaskEditorLogic';

export default function taskEditorLogicTest() {
  describe('TaskEditorLogic', () => {
    it('buildsStableFieldSignature', 0, () => {
      expect(buildEditorSignature(['a', 'b'])).assertEqual('a\u0001b');
      expect(buildEditorSignature(['a', 'b'])).assertEqual(buildEditorSignature(['a', 'b']));
    });

    it('formatsCompactDatePills', 0, () => {
      expect(editorDateLabel('2026-11-17', '2026-11-17')).assertEqual('今天');
      expect(editorDateLabel('2026-11-18', '2026-11-17')).assertEqual('11月18日');
      expect(editorDateLabel('', '2026-11-17')).assertEqual('设日期');
    });

    it('normalizesTagIds', 0, () => {
      expect(normalizeIdList(['a', '', 'b', 'a']).join(',')).assertEqual('a,b');
    });
  });
}
