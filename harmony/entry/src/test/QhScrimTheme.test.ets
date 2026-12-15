import { describe, expect, it } from '@ohos/hypium';
import { qhColors, qhContrast, qhReadableText, qhScrimColor, qhScrimOver } from '../main/ets/theme/QinghuiTheme';

export default function scrimThemeTest() {
  describe('ScrimTheme', () => {
    it('modal scrim composites the page surface toward black', 0, () => {
      expect(qhScrimOver('#FFFFFF', 0.32)).assertEqual('#adadad');
      expect(qhScrimOver('#FFFFFF', 0)).assertEqual('#ffffff');
    });

    it('dark surface keeps its hue under the same scrim', 0, () => {
      expect(qhScrimOver('#171B24', 0.32)).assertEqual('#101218');
    });

    it('both themes use the shared 32 percent modal scrim', 0, () => {
      expect(qhColors(false).scrim).assertEqual('rgba(0, 0, 0, 0.32)');
      expect(qhColors(true).scrim).assertEqual('rgba(0, 0, 0, 0.32)');
      expect(qhColors(false).drawerScrim).assertEqual('rgba(0, 0, 0, 0.32)');
    });

    it('applies the canonical role including the lighter task detail scrim', 0, () => {
      expect(qhScrimColor('bottomMenu')).assertEqual(qhColors(false).scrim);
      expect(qhScrimColor('taskDetail')).assertEqual('rgba(0, 0, 0, 0.28)');
    });

    it('keeps readable default buttons and separates a custom fill from its text color', 0, () => {
      const light = qhColors(false, 'qinghui');
      const dark = qhColors(true, 'qinghui');
      const custom = qhColors(false, 'qinghui', '#F2F26D');
      expect(qhContrast(light.onActionFill, light.actionFill) >= 4.5).assertTrue();
      expect(qhContrast(dark.onActionFill, dark.actionFill) >= 4.5).assertTrue();
      expect(custom.actionFill).assertEqual('#F2F26D');
      expect(custom.primary.toLowerCase() === custom.actionFill.toLowerCase()).assertFalse();
      expect(qhContrast(custom.onActionFill, custom.actionFill) >= 4.5).assertTrue();
      expect(qhReadableText(light.amber, light.canvas, light.ink)).assertEqual(light.ink);
    });
  });
}
