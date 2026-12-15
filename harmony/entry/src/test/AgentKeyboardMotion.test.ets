import { describe, expect, it } from '@ohos/hypium';
import { AgentKeyboardCurve, AgentKeyboardMotion } from '../main/ets/agent/AgentKeyboardMotion';

export default function agentKeyboardMotionTest() {
  describe('AgentKeyboardMotion', () => {
    it('advances linearly and finishes on its exact target', 0, () => {
      const motion = new AgentKeyboardMotion(
        80, 400, AgentKeyboardCurve.LINEAR, 200, [], 1000);
      expect(motion.valueAt(950)).assertEqual(80);
      expect(motion.valueAt(1100)).assertEqual(240);
      expect(motion.doneAt(1199)).assertFalse();
      expect(motion.doneAt(1200)).assertTrue();
      expect(motion.valueAt(1200)).assertEqual(400);
    });

    it('evaluates cubic Bézier values without restarting layout', 0, () => {
      const motion = new AgentKeyboardMotion(
        0, 100, AgentKeyboardCurve.CUBIC_BEZIER, 300, [0.2, 0, 0.2, 1], 0);
      const middle = motion.valueAt(150);
      expect(middle > 50).assertTrue();
      expect(middle < 100).assertTrue();
      expect(motion.valueAt(300)).assertEqual(100);
    });

    it('settles both fallback keyboard springs before the frame driver stops', 0, () => {
      const show = new AgentKeyboardMotion(
        0, 320, AgentKeyboardCurve.SPRING, 0, [0, 1, 342, 37], 0);
      const hide = new AgentKeyboardMotion(
        320, 0, AgentKeyboardCurve.SPRING, 0, [4, 1, 342, 37], 0);
      expect(show.valueAt(0)).assertEqual(0);
      expect(show.valueAt(16) > 0).assertTrue();
      expect(hide.valueAt(16) < 320).assertTrue();
      expect(show.doneAt(1200)).assertTrue();
      expect(hide.doneAt(1200)).assertTrue();
      expect(show.valueAt(1200)).assertEqual(320);
      expect(hide.valueAt(1200)).assertEqual(0);
    });

    it('reverses from the current rendered height without jumping to an endpoint', 0, () => {
      const show = new AgentKeyboardMotion(
        0, 360, AgentKeyboardCurve.SPRING, 0, [0, 1, 342, 37], 0);
      const midpoint = show.valueAt(120);
      expect(midpoint > 0).assertTrue();
      expect(midpoint < 360).assertTrue();

      const hide = new AgentKeyboardMotion(
        midpoint, 0, AgentKeyboardCurve.SPRING, 0, [4, 1, 342, 37], 120);
      expect(hide.valueAt(120)).assertEqual(midpoint);
      expect(hide.valueAt(136) < midpoint).assertTrue();
      expect(hide.doneAt(2000)).assertTrue();
    });

    it('keeps progress callbacks inside the motion range from restarting the target', 0, () => {
      const show = new AgentKeyboardMotion(
        0, 400, AgentKeyboardCurve.SPRING, 0, [0, 1, 342, 37], 0);
      expect(show.resolveReportedTarget(180)).assertEqual(400);
      expect(show.resolveReportedTarget(394)).assertEqual(400);
      expect(show.resolveReportedTarget(420)).assertEqual(400);
      expect(show.resolveReportedTarget(40)).assertEqual(400);
      expect(show.resolveReportedTarget(440)).assertEqual(440);

      const hide = new AgentKeyboardMotion(
        400, 0, AgentKeyboardCurve.SPRING, 0, [4, 1, 342, 37], 0);
      expect(hide.resolveReportedTarget(220)).assertEqual(0);
      expect(hide.resolveReportedTarget(8)).assertEqual(0);
      expect(hide.resolveReportedTarget(420)).assertEqual(0);
      expect(hide.resolveReportedTarget(460)).assertEqual(460);
    });

    it('replaces a non-converging system spring with a bounded fallback without a final jump', 0, () => {
      const motion = new AgentKeyboardMotion(
        0, 100, AgentKeyboardCurve.SPRING, 0, [0, 1, 342, 0.01], 0);
      expect(motion.valueAt(600)).assertEqual(100);
      expect(motion.doneAt(3000)).assertTrue();
    });
  });
}
