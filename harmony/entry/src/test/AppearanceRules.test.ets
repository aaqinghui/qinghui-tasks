import {
  appearanceInlineField, appearanceMatrixSections, appearanceTimelineHourHeight, appearanceTimelineMinute,
  appearanceYearColumns
} from '../main/ets/theme/AppearanceLayouts';
import { decodeTaskFormAppearance } from '../main/ets/forms/TaskFormAppearance';
import { describe, expect, it } from '@ohos/hypium';
import {
  APPEARANCE_LIMIT, AppearanceRules, AppearanceStyle, ResolvedAppearancePage, appearanceDevicePreferences,
  appearanceOrder, appearancePageForScene, exportAppearanceRules, parseAppearanceRules, restoreAppearanceRules
} from '../main/ets/theme/AppearanceRules';
import { APPEARANCE_LAYOUTS, APPEARANCE_PAGES, APPEARANCE_ROLES, APPEARANCE_SCENES } from
  '../main/ets/theme/AppearanceCatalog';
import { APPEARANCE_CASES } from './generated/AppearanceCases';

interface ResolveCase {
  theme: string;
  scene: string;
  role?: string;
  style?: AppearanceStyle;
  layout: Record<string, string>;
  order?: string[];
}

interface LegacyCase {
  input: string;
  expected: AppearanceRules;
}

interface AppearanceCases {
  themes: Record<string, Object>;
  resolve: ResolveCase[];
  rejectAndKeepActive: Object[];
  legacy: LegacyCase;
}

function rejected(text: string): boolean {
  try {
    parseAppearanceRules(text);
    return false;
  } catch (error) {
    return true;
  }
}

export default function appearanceRulesTests(): void {
  describe('AppearanceRules', () => {
    const fixture = JSON.parse(APPEARANCE_CASES) as AppearanceCases;
    fixture.resolve.forEach((sample: ResolveCase) => {
      it(`shared_${sample.theme}_${sample.scene}`, 0, () => {
        const rules = parseAppearanceRules(JSON.stringify(fixture.themes[sample.theme]));
        const page = new ResolvedAppearancePage(rules, appearancePageForScene(sample.scene));
        Object.keys(sample.layout).forEach((key: string) => {
          expect(page.layout(key)).assertEqual(sample.layout[key]);
        });
        if (sample.role !== undefined && sample.style !== undefined) {
          const style = page.role(sample.role);
          if (sample.style.radius !== undefined) {
            expect(style.radius).assertEqual(sample.style.radius);
          }
          if (sample.style.rhythm !== undefined) {
            expect(style.gap).assertEqual(sample.style.rhythm === 'roomy' ? 14 : 10);
          }
        }
        if (sample.order !== undefined) {
          expect(appearanceOrder(rules, sample.scene).join(',')).assertEqual(sample.order.join(','));
        }
      });
    });

    fixture.rejectAndKeepActive.forEach((sample: Object, index: number) => {
      it(`reject_shared_${index}_without_replacing_applied`, 0, () => {
        let current = parseAppearanceRules(JSON.stringify(fixture.themes['mixed']));
        const previous = JSON.stringify(current);
        try {
          current = parseAppearanceRules(JSON.stringify(sample));
        } catch (error) {
          expect((error as Error).message.length > 0).assertTrue();
        }
        expect(JSON.stringify(current)).assertEqual(previous);
      });
    });

    it('maps_the_six_shared_v1_declarations', 0, () => {
      const rules = parseAppearanceRules(fixture.legacy.input);
      const expected = fixture.legacy.expected;
      expect(rules.style?.accent).assertEqual(expected.style?.accent);
      expect(rules.style?.rhythm).assertEqual(expected.style?.rhythm);
      for (const key of ['card', 'button', 'sheet']) {
        expect(rules.components?.[key]?.radius).assertEqual(expected.components?.[key]?.radius);
      }
      expect(rules.layout?.['divider']).assertEqual(expected.layout?.['divider']);
      expect(parseAppearanceRules(JSON.stringify(rules)).version).assertEqual(2);
    });

    it('validates_json_shapes_bounds_and_legacy_whitelist', 0, () => {
      const bad = [
        '{"version":2,', 'null', '[]', '{"version":2,"style":null}', '{"version":2,"mode":"night"}',
        '{"version":2,"brand":"other"}', '{"version":2,"style":{"radius":1.5}}',
        '{"version":2,"components":{"radio":{"bold":true}}}', '{"version":2,"__proto__":{}}',
        '{"version":2,"pages":{"matrix":{"orders":{"filter":["tag","project"]}}}}',
        ':root { --qh-accent:#112233; --qh-accent:#334455; }',
        ':root { --qh-accent:url(file:///somewhere); }', ':root { --qh-list-divider:solid; }',
        ':root { --qh-card-radius:40px; }', '<style>:root{}</style>'
      ];
      bad.forEach((text: string) => { expect(rejected(text)).assertTrue(); });
      expect(parseAppearanceRules('{"version":2,"style":{"radius":0},"components":{"button":{"radius":32}}}')
        .components?.['button']?.radius).assertEqual(32);
    });

    it('caps_original_utf8_input_including_whitespace', 0, () => {
      const minimal = '{"version":2}';
      expect(parseAppearanceRules(minimal + ' '.repeat(APPEARANCE_LIMIT - minimal.length)).version).assertEqual(2);
      expect(rejected(minimal + ' '.repeat(APPEARANCE_LIMIT))).assertTrue();
      expect(rejected(minimal + '\u3000'.repeat(Math.floor(APPEARANCE_LIMIT / 3)))).assertTrue();
    });

    it('keeps_legacy_preferences_and_recovers_from_corrupt_storage', 0, () => {
      const restored = restoreAppearanceRules('{"version":2,"style":{"unknown":1}}');
      const display = appearanceDevicePreferences(restored, 'dark', 'rose', true);
      expect(restored.preset).assertEqual('calm');
      expect(display.mode).assertEqual('dark');
      expect(display.brand).assertEqual('rose');
      expect(display.dynamic).assertTrue();
      const explicit = parseAppearanceRules('{"version":2,"mode":"system","brand":"ocean"}');
      const resolved = appearanceDevicePreferences(restoreAppearanceRules(JSON.stringify(explicit)), 'dark', 'rose', true);
      expect(resolved.mode).assertEqual('system');
      expect(resolved.brand).assertEqual('ocean');
      expect(resolved.dynamic).assertFalse();
    });

    it('inherits_independently_and_switching_preset_keeps_overrides', 0, () => {
      const rules = parseAppearanceRules('{"version":2,"style":{"radius":0,"accent":"#112233"},' +
        '"components":{"button":{"accent":"#445566","rhythm":"roomy"}},"pages":{"editor":' +
        '{"style":{"accent":"#778899"},"components":{"button":{"radius":24}}}}}');
      const edited = new ResolvedAppearancePage(rules, 'editor').role('button');
      expect(edited.radius).assertEqual(24);
      expect(edited.gap).assertEqual(14);
      expect(edited.accent).assertEqual('#778899');
      const inherited = new ResolvedAppearancePage(rules, 'new-page').role('button');
      expect(inherited.radius).assertEqual(0);
      expect(inherited.gap).assertEqual(14);
      expect(inherited.accent).assertEqual('#445566');
      rules.preset = 'compact';
      expect(new ResolvedAppearancePage(rules, 'editor').role('button').radius).assertEqual(24);
      expect(appearanceOrder(rules, 'editor').join(',')).assertEqual('schedule,checklist,tags');
    });

    it('keeps_device_mode_and_brand_out_of_a_layout_only_export', 0, () => {
      const rules = parseAppearanceRules('{"version":2,"preset":"compact","pages":{"editor":{"layout":{"actions":"bottom"}}}}');
      const display = appearanceDevicePreferences(rules, 'dark', 'ocean', true);
      const exported = exportAppearanceRules(rules);
      expect(exported.includes('"mode"')).assertFalse();
      expect(exported.includes('"brand"')).assertFalse();
      expect(display.mode).assertEqual('dark');
      expect(display.brand).assertEqual('ocean');
      expect(new ResolvedAppearancePage(parseAppearanceRules(exported), 'editor').layout('actions')).assertEqual('bottom');
    });

    it('uses_shared_default_radii_spacing_and_explicit_radius', 0, () => {
      const calm = new ResolvedAppearancePage(new AppearanceRules(), 'editor');
      const compact = new ResolvedAppearancePage(parseAppearanceRules('{"version":2,"preset":"compact"}'), 'editor');
      expect(calm.role('button').radius).assertEqual(12);
      expect(compact.role('button').radius).assertEqual(8);
      expect(calm.role('row').gap).assertEqual(10);
      expect(compact.role('row').gap).assertEqual(6);
      for (const preset of ['calm', 'compact']) {
        const rules = parseAppearanceRules(`{"version":2,"preset":"${preset}","style":{"radius":20,"rhythm":"roomy"}}`);
        expect(new ResolvedAppearancePage(rules, 'editor').role('button').radius).assertEqual(20);
        expect(new ResolvedAppearancePage(rules, 'editor').role('row').gap).assertEqual(14);
      }
    });

    it('uses_the_same_time_coordinates_and_reflows_narrow_or_large_text', 0, () => {
      for (const size of ['regular', 'dense']) {
        const height = appearanceTimelineHourHeight(size);
        expect(height >= 48).assertTrue();
        expect(appearanceTimelineMinute(9.25 * height, height)).assertEqual(9 * 60 + 15);
      }
      expect(appearanceYearColumns('centre', 390, false)).assertEqual(3);
      expect(appearanceYearColumns('left', 390, false)).assertEqual(2);
      expect(appearanceInlineField('inline', 320, false)).assertFalse();
      expect(appearanceInlineField('inline', 390, true)).assertFalse();
      expect(appearanceMatrixSections('grid', 390, true)).assertTrue();
    });

    it('retains_form_host_fallback_for_old_or_broken_bindings', 0, () => {
      expect(decodeTaskFormAppearance('').surface).assertEqual('');
      expect(decodeTaskFormAppearance('{}').radius).assertEqual(16);
      expect(decodeTaskFormAppearance('{"surface":"#FFFFFF","gap":200}').gap).assertEqual(10);
    });

    it('matches_catalog_and_defaults_every_scene', 0, () => {
      expect(Object.keys(APPEARANCE_SCENES).length).assertEqual(38);
      expect(Object.keys(APPEARANCE_PAGES).length).assertEqual(24);
      expect(Object.keys(APPEARANCE_ROLES).length).assertEqual(28);
      expect(Object.keys(APPEARANCE_LAYOUTS).length).assertEqual(13);
      const rules = new AppearanceRules();
      for (const scene of Object.keys(APPEARANCE_SCENES)) {
        const order = appearanceOrder(rules, scene);
        expect(order.length).assertEqual(Object.keys(APPEARANCE_SCENES[scene].slots).length);
      }
    });
  });
}
