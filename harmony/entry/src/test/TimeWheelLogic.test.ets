import { describe, expect, it } from '@ohos/hypium';
import {
  normalizeWheelIndex,
  repeatWheelValues,
  wheelCycleOffset,
  wheelVirtualIndex
} from '../main/ets/data/TimeWheelLogic';

export default function timeWheelLogicTest() {
  describe('TimeWheelLogic', () => {
    it('normalizesMinuteIndicesAcrossCycles', 0, () => {
      expect(normalizeWheelIndex(0, 60)).assertEqual(0);
      expect(normalizeWheelIndex(59, 60)).assertEqual(59);
      expect(normalizeWheelIndex(60, 60)).assertEqual(0);
      expect(normalizeWheelIndex(119, 60)).assertEqual(59);
      expect(normalizeWheelIndex(-1, 60)).assertEqual(59);
    });

    it('centersSelectedHourInsideRepeatedValues', 0, () => {
      const values: string[] = [];
      for (let index = 0; index < 24; index += 1) {
        values.push(index < 10 ? `0${index}` : `${index}`);
      }
      const repeated = repeatWheelValues(values);
      expect(repeated.length).assertEqual(168);
      expect(wheelCycleOffset(24)).assertEqual(72);
      expect(wheelVirtualIndex(0, 24)).assertEqual(72);
      expect(wheelVirtualIndex(23, 24)).assertEqual(95);
      expect(repeated[71]).assertEqual('23');
      expect(repeated[72]).assertEqual('00');
      expect(repeated[73]).assertEqual('01');
      expect(repeated[96]).assertEqual('00');
    });
  });
}
