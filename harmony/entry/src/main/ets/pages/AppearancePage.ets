// Appearance rule editor: edits a draft AppearanceRules tree, previews it per scene and
// commits only through onApply. Import/export use the same serialized rule format as
// Android so a profile can move between platforms. Android mirror:
// appearance/AppearanceSettingsScreen.kt + AppearanceCodec.kt; token contract:
// design/tokens.json.
import { QhModalFrame } from '../components/QhModalFrame';
import { AppearanceDraftPreview } from '../components/AppearanceDraftPreview';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhButton, QhIconButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhTopBar } from '../components/QhNavigation';
import { QhSettingsActionRow, QhSettingsSectionTitle, QhSettingsSurface } from '../components/QhSettings';
import { QhChoiceDialog } from '../components/QhChoiceDialog';
import { QhFormHost } from '../components/QhFormHost';
import {
  APPEARANCE_LAYOUTS, APPEARANCE_PAGES, APPEARANCE_PRESETS, APPEARANCE_ROLES, APPEARANCE_SCENES
} from '../theme/AppearanceCatalog';
import { qhAppearance, qhOrder, qhRole } from '../theme/AppearanceTheme';
import {
  AppearanceLayer, AppearancePageRules, AppearanceRules, AppearanceStyle, ResolvedAppearancePage,
  appearanceOrder, appearancePageForScene, exportAppearanceRules, parseAppearanceRules, validAppearanceAccent
} from '../theme/AppearanceRules';
import { QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

const PAGE_KEYS: string[] = Object.keys(APPEARANCE_PAGES);
const SCENE_KEYS: string[] = Object.keys(APPEARANCE_SCENES);
const ROLE_KEYS: string[] = Object.keys(APPEARANCE_ROLES);
const LAYOUT_KEYS: string[] = Object.keys(APPEARANCE_LAYOUTS);
const RHYTHM_KEYS: string[] = ['compact', 'regular', 'roomy'];
const RHYTHM_NAMES: string[] = ['紧凑', '常规', '宽松'];
const RADIUS_VALUES: string[] = Array.from({ length: 33 }, (_: Object, index: number) => `${index}`);

@ComponentV2
export struct AppearancePage {
  @Provider('qhAppearancePage') appearancePage: string = 'appearance';
  @Param dark: boolean = false;
  @Param systemDark: boolean = false;
  @Param largeFont: boolean = false;
  @Param palette: string = 'qinghui';
  @Param active: AppearanceRules = new AppearanceRules();
  @Event onClose: () => void = () => {};
  @Event onApply: (rules: AppearanceRules) => Promise<boolean> = async (_: AppearanceRules) => false;
  @Local draft: AppearanceRules = new AppearanceRules();
  @Local scene: string = 'editor';
  @Local previewScene: string = 'editor';
  @Local scope: string = '';
  @Local role: string = '';
  @Local layoutKey: string = 'actions';
  @Local accent: string = '';
  @Local rulesText: string = '';
  @Local status: string = '';
  @Local invalid: boolean = false;
  @BuilderParam displayContent: () => void;
  @Local previewOpen: boolean = false;
  @Local advanced: boolean = false;
  @Local rulesExpanded: boolean = false;
  @Local busy: boolean = false;
  @Local pickerKind: string = '';
  @Local pickerLayoutKey: string = 'actions';
  @Local accentEditorOpen: boolean = false;
  @Local accentInvalid: boolean = false;

  aboutToAppear(): void {
    this.draft = parseAppearanceRules(JSON.stringify(this.active));
  }

  private currentStyle(): AppearanceStyle | undefined {
    const layer: AppearanceLayer | undefined = this.scope === '' ? this.draft : this.draft.pages?.[this.scope];
    return this.role === '' ? layer?.style : layer?.components?.[this.role];
  }

  private orderableScenes(): string[] {
    if (this.scope === '') {
      return [];
    }
    return SCENE_KEYS.filter((key: string) => {
      const definition = APPEARANCE_SCENES[key];
      return Object.keys(definition.slots).length > 1 &&
        definition.page === this.scope;
    });
  }

  private currentLayoutValue(key: string): string {
    const layer: AppearanceLayer | undefined =
      this.scope === '' ? this.draft : this.draft.pages?.[this.scope];
    const value = layer?.layout?.[key] ?? '';
    if (value.length > 0) {
      return APPEARANCE_LAYOUTS[key].choices[value] ?? value;
    }
    const presetValue = APPEARANCE_PRESETS[this.draft.preset]?.[key] ??
      Object.keys(APPEARANCE_LAYOUTS[key].choices)[0];
    return `继承 · ${APPEARANCE_LAYOUTS[key].choices[presetValue] ?? presetValue}`;
  }

  private effectiveAccent(): string {
    return new ResolvedAppearancePage(this.draft, this.scope).role(this.role).accent;
  }

  private accentDescription(): string {
    const explicit = this.currentStyle()?.accent;
    if (explicit !== undefined && explicit.length > 0) {
      return explicit;
    }
    const effective = this.effectiveAccent();
    return effective.length > 0 ? `继承 · ${effective}` : '继承';
  }

  private hasSceneOrderOverride(): boolean {
    const page = this.draft.pages?.[appearancePageForScene(this.scene)];
    return page?.orders?.[this.scene] !== undefined;
  }

  private pickerOptions(): string[] {
    if (this.pickerKind === 'scope') {
      return ['全局'].concat(PAGE_KEYS.map((key: string) => APPEARANCE_PAGES[key]));
    }
    if (this.pickerKind === 'role') {
      return ['所有控件'].concat(ROLE_KEYS.map((key: string) => APPEARANCE_ROLES[key]));
    }
    if (this.pickerKind === 'radius') {
      return ['继承'].concat(RADIUS_VALUES);
    }
    if (this.pickerKind === 'rhythm') {
      return ['继承'].concat(RHYTHM_NAMES);
    }
    if (this.pickerKind === 'layout') {
      return LAYOUT_KEYS.map((key: string) => APPEARANCE_LAYOUTS[key].label);
    }
    if (this.pickerKind === 'layoutValue') {
      return ['继承'].concat(Object.values(APPEARANCE_LAYOUTS[this.pickerLayoutKey].choices));
    }
    if (this.pickerKind === 'scene') {
      return this.orderableScenes().map((key: string) => APPEARANCE_SCENES[key].label);
    }
    if (this.pickerKind === 'previewScene') {
      return SCENE_KEYS.map((key: string) => APPEARANCE_SCENES[key].label);
    }
    return [];
  }

  private pickerSelectedIndex(): number {
    if (this.pickerKind === 'scope') {
      return this.scope === '' ? 0 : PAGE_KEYS.indexOf(this.scope) + 1;
    }
    if (this.pickerKind === 'role') {
      return this.role === '' ? 0 : ROLE_KEYS.indexOf(this.role) + 1;
    }
    if (this.pickerKind === 'radius') {
      const radius = this.currentStyle()?.radius;
      return radius === undefined ? 0 : Math.max(0, Math.min(32, radius)) + 1;
    }
    if (this.pickerKind === 'rhythm') {
      const rhythm = this.currentStyle()?.rhythm ?? '';
      return Math.max(0, RHYTHM_KEYS.indexOf(rhythm) + 1);
    }
    if (this.pickerKind === 'layout') {
      return Math.max(0, LAYOUT_KEYS.indexOf(this.pickerLayoutKey));
    }
    if (this.pickerKind === 'layoutValue') {
      const layer: AppearanceLayer | undefined =
        this.scope === '' ? this.draft : this.draft.pages?.[this.scope];
      const selected = layer?.layout?.[this.pickerLayoutKey] ?? '';
      return selected.length === 0
        ? 0
        : Object.keys(APPEARANCE_LAYOUTS[this.pickerLayoutKey].choices).indexOf(selected) + 1;
    }
    if (this.pickerKind === 'scene') {
      return Math.max(0, this.orderableScenes().indexOf(this.scene));
    }
    if (this.pickerKind === 'previewScene') {
      return Math.max(0, SCENE_KEYS.indexOf(this.previewScene));
    }
    return -1;
  }

  private pickerTitle(): string {
    if (this.pickerKind === 'scope') { return '作用范围'; }
    if (this.pickerKind === 'role') { return '控件类型'; }
    if (this.pickerKind === 'radius') { return '圆角'; }
    if (this.pickerKind === 'rhythm') { return '间距'; }
    if (this.pickerKind === 'layout') { return '布局项目'; }
    if (this.pickerKind === 'layoutValue') {
      return APPEARANCE_LAYOUTS[this.pickerLayoutKey].label;
    }
    if (this.pickerKind === 'previewScene') {
      return '预览场景';
    }
    return '区块所属场景';
  }

  private applyPicker(index: number): void {
    if (this.pickerKind === 'scope') {
      this.changeScope(index);
    } else if (this.pickerKind === 'role') {
      this.role = index === 0 ? '' : ROLE_KEYS[index - 1];
      this.accent = this.currentStyle()?.accent ?? '';
    } else if (this.pickerKind === 'radius') {
      this.reviseStyle((style: AppearanceStyle) => {
        style.radius = index === 0 ? undefined : index - 1;
      });
    } else if (this.pickerKind === 'rhythm') {
      this.reviseStyle((style: AppearanceStyle) => {
        style.rhythm = index === 0 ? undefined : RHYTHM_KEYS[index - 1];
      });
    } else if (this.pickerKind === 'layout') {
      this.pickerLayoutKey = LAYOUT_KEYS[index];
    } else if (this.pickerKind === 'layoutValue') {
      this.revise((next: AppearanceRules) => {
        const layer = this.layer(next);
        const current = layer.layout ?? {} as Record<string, string>;
        const layout: Record<string, string> = {};
        for (const key of Object.keys(current)) {
          if (key !== this.pickerLayoutKey) {
            layout[key] = current[key];
          }
        }
        if (index > 0) {
          layout[this.pickerLayoutKey] =
            Object.keys(APPEARANCE_LAYOUTS[this.pickerLayoutKey].choices)[index - 1];
        }
        layer.layout = layout;
      });
    } else if (this.pickerKind === 'scene') {
      this.scene = this.orderableScenes()[index];
    } else if (this.pickerKind === 'previewScene') {
      this.previewScene = SCENE_KEYS[index];
    }
    this.pickerKind = '';
  }

  private layer(draft: AppearanceRules): AppearanceLayer {
    if (this.scope === '') {
      return draft;
    }
    return this.pageRules(draft, this.scope);
  }

  private pageRules(draft: AppearanceRules, key: string): AppearancePageRules {
    const pages: Record<string, AppearancePageRules> = draft.pages ?? {};
    draft.pages = pages;
    const page = pages[key] ?? new AppearancePageRules();
    pages[key] = page;
    return page;
  }

  // Every edit clones through JSON instead of mutating this.draft, because nested
  // AppearanceRules objects also belong to the last applied profile; a shallow edit would
  // change the live theme before the user presses Apply.
  private revise(change: (draft: AppearanceRules) => void): void {
    const next = parseAppearanceRules(JSON.stringify(this.draft));
    change(next);
    this.draft = next;
    this.status = '';
    this.invalid = false;
  }

  private reviseStyle(change: (style: AppearanceStyle) => void): void {
    this.revise((next: AppearanceRules) => {
      const layer = this.layer(next);
      if (this.role === '') {
        layer.style = layer.style ?? new AppearanceStyle();
        change(layer.style);
      } else {
        const components: Record<string, AppearanceStyle> = layer.components ?? {};
        layer.components = components;
        const style = components[this.role] ?? new AppearanceStyle();
        components[this.role] = style;
        change(style);
      }
    });
  }

  private changeScope(index: number): void {
    this.scope = index === 0 ? '' : PAGE_KEYS[index - 1];
    this.scene = this.orderableScenes()[0] ?? SCENE_KEYS[0];
    this.accent = this.currentStyle()?.accent ?? '';
  }

  private order(delta: number, slot: string): void {
    const sequence = appearanceOrder(this.draft, this.scene).slice();
    const source = sequence.indexOf(slot);
    const target = source + delta;
    if (source < 0 || target < 0 || target >= sequence.length) {
      return;
    }
    sequence[source] = sequence[target];
    sequence[target] = slot;
    this.revise((next: AppearanceRules) => {
      const page = this.pageRules(next, appearancePageForScene(this.scene));
      const orders: Record<string, string[]> = page.orders ?? {};
      orders[this.scene] = sequence;
      page.orders = orders;
    });
  }

  private resetOrder(): void {
    this.revise((next: AppearanceRules) => {
      const page = next.pages?.[appearancePageForScene(this.scene)];
      if (page?.orders !== undefined) {
        const current = page.orders;
        const inherited: Record<string, string[]> = {};
        for (const key of Object.keys(current)) {
          if (key !== this.scene) {
            inherited[key] = current[key];
          }
        }
        page.orders = inherited;
      }
    });
  }

  private importRules(): void {
    try {
      const next = parseAppearanceRules(this.rulesText);
      this.draft = next;
      this.accent = this.currentStyle()?.accent ?? '';
      this.status = '已载入草稿。点按「应用」保存到本机。';
      this.invalid = false;
    } catch (error) {
      this.status = (error as Error).message;
      this.invalid = true;
    }
  }

  private async exportRules(): Promise<void> {
    this.rulesText = exportAppearanceRules(this.draft);
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.rulesText));
      this.status = '已把草稿规则复制到剪贴板。';
    } catch (error) {
      this.status = '规则已填入文本框，可选中并复制。';
    }
    this.invalid = false;
  }

  private async copyRules(): Promise<void> {
    this.rulesText = exportAppearanceRules(this.draft);
    try {
      await pasteboard.getSystemPasteboard().setData(
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.rulesText)
      );
      this.status = '已复制草稿规则。';
    } catch (error) {
      this.status = '规则已填入文本框，可选中并复制。';
    }
    this.invalid = false;
  }

  private async apply(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      if (await this.onApply(this.draft)) {
        this.status = '外观已应用。';
        this.invalid = false;
      } else {
        this.status = '保存失败。已应用的外观保持原样，可重试。';
        this.invalid = true;
      }
    } finally {
      this.busy = false;
    }
  }

  @Computed
  get preview(): ResolvedAppearancePage {
    return new ResolvedAppearancePage(this.draft, appearancePageForScene(this.previewScene));
  }

  private previewDark(): boolean {
    return this.draft.mode === 'dark' || (this.draft.mode === 'system' ? this.systemDark :
      (this.draft.mode === undefined && this.dark));
  }

  @Builder
  previewGroup() {
    Column({ space: QhSpacing.xs }) {
      QhSettingsActionRow({
        page: 'appearance',
        dark: this.dark,
        icon: 'settings_suggest',
        title: '预览场景',
        description: APPEARANCE_SCENES[this.previewScene].label,
        onTap: () => { this.pickerKind = 'previewScene'; }
      })
      AppearanceDraftPreview({ scene: this.previewScene, order: appearanceOrder(this.draft, this.previewScene),
        resolved: this.preview, dark: this.previewDark(), palette: this.draft.brand ?? this.palette,
        largeFont: this.largeFont })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  advancedGroup() {
    Column({ space: QhSpacing.xs }) {
      QhSettingsSectionTitle({ title: '自定义', page: 'appearance', dark: this.dark })
      QhSettingsSurface({ page: 'appearance', dark: this.dark }) {
        QhSettingsActionRow({
          page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '页面与控件',
          description: this.advanced ? '收起' : '', onTap: () => { this.advanced = !this.advanced; }
        })
      }
      if (this.advanced) {
        QhSettingsSurface({ page: 'appearance', dark: this.dark }) {
          Column() {
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '作用范围',
              description: APPEARANCE_PAGES[this.scope] ?? '全局',
              onTap: () => { this.pickerKind = 'scope'; }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '控件类型',
              description: APPEARANCE_ROLES[this.role] ?? '所有控件',
              onTap: () => { this.pickerKind = 'role'; }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '圆角',
              description: this.currentStyle()?.radius === undefined
                ? '继承' : `${this.currentStyle()?.radius}`,
              onTap: () => { this.pickerKind = 'radius'; }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '间距',
              description: RHYTHM_NAMES[RHYTHM_KEYS.indexOf(this.currentStyle()?.rhythm ?? '')] ?? '继承',
              onTap: () => { this.pickerKind = 'rhythm'; }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'palette', title: '强调色',
              description: this.accentDescription(),
              onTap: () => {
                this.accent = this.currentStyle()?.accent ?? '';
                this.accentInvalid = false;
                this.accentEditorOpen = true;
              }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest', title: '布局项目',
              description: APPEARANCE_LAYOUTS[this.pickerLayoutKey].label,
              onTap: () => { this.pickerKind = 'layout'; }
            })
            QhSettingsActionRow({
              page: 'appearance', dark: this.dark, icon: 'settings_suggest',
              title: APPEARANCE_LAYOUTS[this.pickerLayoutKey].label,
              description: this.currentLayoutValue(this.pickerLayoutKey),
              onTap: () => { this.pickerKind = 'layoutValue'; }
            })
            if (this.orderableScenes().length > 0) {
              QhSettingsActionRow({
                page: 'appearance', dark: this.dark, icon: 'calendar', title: '区块所属场景',
                description: APPEARANCE_SCENES[this.scene].label,
                onTap: () => { this.pickerKind = 'scene'; }
              })
              ForEach(appearanceOrder(this.draft, this.scene), (slot: string, index: number) => {
                Row() {
                  Text(APPEARANCE_SCENES[this.scene].slots[slot])
                    .layoutWeight(1)
                    .fontSize(QhType.titleSmallSize)
                    .fontColor(qhColors(this.dark).ink)
                  QhIconButton({
                    icon: 'chevron_up',
                    label: `上移${APPEARANCE_SCENES[this.scene].slots[slot]}`,
                    dark: this.dark,
                    isEnabled: index > 0,
                    onTap: () => { this.order(-1, slot); }
                  })
                  QhIconButton({
                    icon: 'chevron_down',
                    label: `下移${APPEARANCE_SCENES[this.scene].slots[slot]}`,
                    dark: this.dark,
                    isEnabled: index + 1 < appearanceOrder(this.draft, this.scene).length,
                    onTap: () => { this.order(1, slot); }
                  })
                }
                .width('100%')
                .constraintSize({ minHeight: QhControl.minTouch })
                .padding({ left: QhSpacing.md, right: QhSpacing.xs })
              }, (slot: string, index: number) => `${index}:${slot}`)
              Row() {
                QhTextButton({
                  label: '恢复区块继承',
                  dark: this.dark,
                  isEnabled: this.hasSceneOrderOverride(),
                  onTap: () => { this.resetOrder(); }
                })
              }.width('100%')
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
        QhTextButton({ label: '恢复布局默认', dark: this.dark, onTap: () => {
          this.revise((next: AppearanceRules) => {
            next.preset = 'calm';
            next.style = undefined;
            next.components = undefined;
            next.layout = undefined;
            next.pages = undefined;
          });
          this.accent = '';
        } })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  themeRules() {
    Column({ space: QhSpacing.xs }) {
      QhSettingsSurface({ page: 'appearance', dark: this.dark }) {
        QhSettingsActionRow({
          page: 'appearance', dark: this.dark, icon: 'palette', title: '主题规则',
          description: this.rulesExpanded ? '收起' : '导入或导出',
          onTap: () => { this.rulesExpanded = !this.rulesExpanded; }
        })
      }
      if (this.rulesExpanded) {
        QhSettingsSurface({ page: 'appearance', dark: this.dark }) {
          Column({ space: QhSpacing.xs }) {
            QhTextField({
              label: '主题 JSON 或 v1 变量',
              labelInside: true,
              value: this.rulesText,
              dark: this.dark,
              multiline: true,
              onValueChange: (value: string) => { this.rulesText = value; }
            })
            Flex({ wrap: FlexWrap.Wrap }) {
              if (this.draft.mode !== undefined) {
                QhTextButton({
                  label: '规则沿用本机模式',
                  dark: this.dark,
                  onTap: () => {
                    this.revise((next: AppearanceRules) => { next.mode = undefined; });
                  }
                })
              }
              if (this.draft.brand !== undefined) {
                QhTextButton({
                  label: '规则沿用本机配色',
                  dark: this.dark,
                  onTap: () => {
                    this.revise((next: AppearanceRules) => { next.brand = undefined; });
                  }
                })
              }
              QhTextButton({ label: '导入到草稿', dark: this.dark, onTap: () => { this.importRules(); } })
              QhTextButton({ label: '导出草稿', dark: this.dark, onTap: () => { this.exportRules(); } })
              QhTextButton({ label: '复制规则', dark: this.dark, onTap: () => { this.copyRules(); } })
            }
          }.width('100%').padding(QhSpacing.sm).alignItems(HorizontalAlign.Start)
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  private hasChanges(): boolean { return exportAppearanceRules(this.draft) !== exportAppearanceRules(this.active); }

  @Builder
  footer() {
    if (this.advanced || this.rulesExpanded) {
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({ label: '预览草稿', dark: this.dark, isEnabled: !this.busy,
          onTap: () => { this.previewOpen = true; } })
        QhButton({ label: '应用', dark: this.dark, isEnabled: this.hasChanges() && !this.busy,
          loading: this.busy, onTap: () => { this.apply(); } })
      }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.md }).backgroundColor(qhColors(this.dark).surface)
    }
  }

  @Builder
  accentEditorFields() {
    Column({ space: QhSpacing.xs }) {
      QhTextField({
        label: '#RRGGBB',
        labelInside: true,
        value: this.accent,
        dark: this.dark,
        isError: this.accentInvalid,
        helper: this.accentInvalid ? '请输入六位色值' : '',
        onValueChange: (value: string) => {
          this.accent = value.substring(0, 7);
          this.accentInvalid = false;
        }
      })
    }.width('100%')
  }

  @Builder
  accentEditor() {
    QhFormHost({
      presentation: 'dialog',
      page: 'appearance',
      title: '强调色',
      dark: this.dark,
      primaryLabel: '设为例外',
      secondaryLabel: '恢复继承',
      onSecondary: () => {
        this.reviseStyle((style: AppearanceStyle) => {
          style.accent = undefined;
        });
        this.accent = '';
        this.accentEditorOpen = false;
      },
      onDismiss: () => { this.accentEditorOpen = false; },
      onPrimary: () => {
        if (!validAppearanceAccent(this.accent)) {
          this.accentInvalid = true;
          return;
        }
        this.reviseStyle((style: AppearanceStyle) => {
          style.accent = this.accent.toUpperCase();
        });
        this.accentEditorOpen = false;
      },
      body: () => { this.accentEditorFields() }
    })
  }

  @Builder
  settings() {
    Column() {
      QhTopBar({ title: QhInteractionRules.settingsHomeLabel('appearance'), dark: this.dark,
        showBack: true, showSearch: false, showMore: false,
        onBack: () => { if (!this.busy) { this.onClose(); } } })
      if (qhAppearance('appearance').layout('actions') === 'top') {
        this.footer()
      }
      Scroll() {
        Column({ space: qhRole('appearance', 'card').gap }) {
          ForEach(qhOrder('appearance'), (slot: string) => {
            if (slot === 'group2') {
              this.displayContent()
            } else if (slot === 'group3') {
              this.advancedGroup()
            }
          }, (slot: string) => slot)
          this.themeRules()
        }
        .width('100%')
        .padding(QhSpacing.md)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      if (this.status !== '') {
        Text(this.status)
          .width('100%')
          .padding(QhSpacing.sm)
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .maxLines(3)
          .fontColor(this.invalid ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
          .accessibilityGroup(true)
      }
      if (qhAppearance('appearance').layout('actions') === 'bottom') {
        this.footer()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  previewPanel() {
    Column() {
      QhTopBar({ title: '草稿预览', dark: this.previewDark(), showBack: true, showSearch: false, showMore: false,
        onBack: () => { this.previewOpen = false; } })
      Scroll() { this.previewGroup() }.width('100%').layoutWeight(1).align(Alignment.TopStart)
        .padding(QhSpacing.sm).scrollBar(BarState.Off)
    }.width('100%').height('100%').backgroundColor(qhColors(this.previewDark()).canvas)
  }

  build() {
    Stack() {
      Column() { this.settings() }.width('100%').height('100%')
        .accessibilityLevel(this.previewOpen ? 'no-hide-descendants' : 'auto')
      if (this.previewOpen) {
        QhModalFrame({ dark: this.previewDark(), onDismiss: () => { this.previewOpen = false; }, panel: () => { this.previewPanel() } })
      }
      if (this.pickerKind.length > 0) {
        QhChoiceDialog({
          page: 'appearance',
          title: this.pickerTitle(),
          options: this.pickerOptions(),
          selectedIndex: this.pickerSelectedIndex(),
          dark: this.dark,
          closeLabel: '返回',
          onSelect: (index: number) => { this.applyPicker(index); },
          onClose: () => { this.pickerKind = ''; }
        })
      }
      if (this.accentEditorOpen) {
        this.accentEditor()
      }
    }.width('100%').height('100%')
  }
}
