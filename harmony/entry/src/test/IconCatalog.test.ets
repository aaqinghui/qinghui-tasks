import { describe, expect, it } from '@ohos/hypium';
import { parseQhHexColor } from '../main/ets/data/IconColor';
import {
  QH_ICON_NAMES,
  QH_ICON_SOURCE_COUNT,
  QH_ICON_SOURCE_HASH
} from '../main/ets/data/QhIconNames';
import { legacyQhGlyphName } from '../main/ets/data/IconSemantics';

const REQUIRED_ICONS: string[] = [
  'reminder',
  'repeat',
  'pin',
  'link',
  'settings',
  'filter',
  'sort',
  'checklist',
  'tag',
  'completed',
  'edit',
  'delete',
  'flag',
  'person',
  'assistant',
  'folder_open',
  'visibility',
  'visibility_off'
];

export default function iconCatalogTest() {
  describe('IconCatalog', () => {
    it('coversAllSharedSvgSemantics', 0, () => {
      expect(QH_ICON_SOURCE_COUNT).assertEqual(50);
      expect(QH_ICON_NAMES.length).assertEqual(QH_ICON_SOURCE_COUNT);
      expect(QH_ICON_SOURCE_HASH.length).assertEqual(64);
    });

    it('hasNoDuplicateSemanticNames', 0, () => {
      expect(new Set<string>(QH_ICON_NAMES).size).assertEqual(QH_ICON_SOURCE_COUNT);
    });

    it('coversAuditedHighFrequencyIcons', 0, () => {
      for (const name of REQUIRED_ICONS) {
        expect(QH_ICON_NAMES.includes(name)).assertTrue();
      }
    });

    it('parsesThemeHexColors', 0, () => {
      const color = parseQhHexColor('#4D6EF5');
      expect(color.red).assertEqual(77);
      expect(color.green).assertEqual(110);
      expect(color.blue).assertEqual(245);
      expect(color.alpha).assertEqual(255);
    });

    it('keepsLegacyGlyphAliasesSemantic', 0, () => {
      expect(legacyQhGlyphName('plus')).assertEqual('add');
      expect(legacyQhGlyphName('task')).assertEqual('list');
      expect(legacyQhGlyphName('more')).assertEqual('more_vertical');
      expect(legacyQhGlyphName('back')).assertEqual('arrow_back');
      expect(legacyQhGlyphName('chevron')).assertEqual('chevron_right');
    });
  });
}
