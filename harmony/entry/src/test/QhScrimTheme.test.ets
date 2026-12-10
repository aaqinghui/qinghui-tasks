import { describe, expect, it } from '@ohos/hypium';
import { qhColors, qhScrimOver } from '../main/ets/theme/QinghuiTheme';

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
  });
}
