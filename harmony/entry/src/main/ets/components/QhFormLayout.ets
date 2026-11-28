import { LengthMetrics } from '@kit.ArkUI';

// An auto-height Column ignores flexShrink. A form's scroll area must yield to its actions.
export function qhFormColumn(space: number = 0): FlexOptions {
  return {
    direction: FlexDirection.Column,
    alignItems: ItemAlign.Stretch,
    space: { main: LengthMetrics.vp(space) }
  };
}
