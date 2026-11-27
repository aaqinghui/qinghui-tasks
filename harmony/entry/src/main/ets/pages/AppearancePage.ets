import { QhModalFrame } from '../components/QhModalFrame';
import { AppearanceDraftPreview } from '../components/AppearanceDraftPreview';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhButton, QhIconButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhSegmented, QhTopBar } from '../components/QhNavigation';
import { QhSettingsActionRow, QhSettingsSectionTitle, QhSettingsSurface } from '../components/QhSettings';
import {
  APPEARANCE_LAYOUTS, APPEARANCE_PAGES, APPEARANCE_ROLES, APPEARANCE_SCENES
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

  aboutToAppear(): void {
    this.draft = parseAppearanceRules(JSON.stringify(this.active));
  }

  private currentStyle(): AppearanceStyle | undefined {
    const layer: AppearanceLayer | undefined = this.scope === '' ? this.draft : this.draft.pages?.[this.scope];
    return this.role === '' ? layer?.style : layer?.components?.[this.role];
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
    if (this.scope !== '') {
      this.scene = SCENE_KEYS.find((key: string) => APPEARANCE_SCENES[key].page === this.scope) ?? 'editor';
    }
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

  private options(labels: string[]): SelectOption[] {
    return labels.map((label: string): SelectOption => ({ value: label }));
  }

  @Computed
  get preview(): ResolvedAppearancePage {
    return new ResolvedAppearancePage(this.draft, appearancePageForScene(this.scene));
  }

  private previewDark(): boolean {
    return this.draft.mode === 'dark' || (this.draft.mode === 'system' ? this.systemDark :
      (this.draft.mode === undefined && this.dark));
  }

  @Builder
  previewGroup() {
    Column({ space: QhSpacing.xs }) {
      Select(this.options(SCENE_KEYS.map((key: string) => APPEARANCE_SCENES[key].label)))
        .selected(SCENE_KEYS.indexOf(this.scene))
        .value(APPEARANCE_SCENES[this.scene].label)
        .constraintSize({ minHeight: QhControl.minTouch })
        .accessibilityDescription('预览场景')
        .onSelect((index: number) => { this.scene = SCENE_KEYS[index]; })
      AppearanceDraftPreview({ scene: this.scene, order: appearanceOrder(this.draft, this.scene),
        resolved: this.preview, dark: this.previewDark(), palette: this.draft.brand ?? this.palette,
        largeFont: this.largeFont })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  layoutEditor() {
    Column({ space: QhSpacing.xs }) {
      Text('排布').fontSize(QhType.titleSmallSize).fontColor(qhColors(this.dark).ink)
      Select(this.options(LAYOUT_KEYS.map((key: string) => APPEARANCE_LAYOUTS[key].label)))
        .selected(LAYOUT_KEYS.indexOf(this.layoutKey))
        .value(APPEARANCE_LAYOUTS[this.layoutKey].label)
        .constraintSize({ minHeight: QhControl.minTouch })
        .accessibilityDescription('布局项目')
        .onSelect((index: number) => { this.layoutKey = LAYOUT_KEYS[index]; })
      Select(this.options(['继承'].concat(Object.values(APPEARANCE_LAYOUTS[this.layoutKey].choices))))
        .value(APPEARANCE_LAYOUTS[this.layoutKey].choices[
          (this.scope === '' ? this.draft : this.draft.pages?.[this.scope])?.layout?.[this.layoutKey] ?? ''] ?? '继承')
        .constraintSize({ minHeight: QhControl.minTouch })
        .accessibilityDescription('排布取值')
        .onSelect((index: number) => {
          this.revise((next: AppearanceRules) => {
            const layer = this.layer(next);
            const current = layer.layout ?? {} as Record<string, string>;
            const layout: Record<string, string> = {};
            for (const key of Object.keys(current)) {
              if (key !== this.layoutKey) {
                layout[key] = current[key];
              }
            }
            if (index > 0) {
              layout[this.layoutKey] = Object.keys(APPEARANCE_LAYOUTS[this.layoutKey].choices)[index - 1];
            }
            layer.layout = layout;
          });
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  styleEditor() {
    Column({ space: QhSpacing.xs }) {
      Text('控件样式').fontSize(QhType.titleSmallSize).fontColor(qhColors(this.dark).ink)
      Select(this.options(['全部控件'].concat(ROLE_KEYS.map((key: string) => APPEARANCE_ROLES[key]))))
        .value(APPEARANCE_ROLES[this.role] ?? '全部控件')
        .constraintSize({ minHeight: QhControl.minTouch })
        .accessibilityDescription('控件类型')
        .onSelect((index: number) => {
          this.role = index === 0 ? '' : ROLE_KEYS[index - 1];
          this.accent = this.currentStyle()?.accent ?? '';
        })
      Flex({ wrap: FlexWrap.Wrap }) {
        Select(this.options(['圆角 · 继承'].concat(RADIUS_VALUES)))
          .value(this.currentStyle()?.radius === undefined ? '圆角 · 继承' : `圆角 · ${this.currentStyle()?.radius}`)
          .constraintSize({ minHeight: QhControl.minTouch })
          .accessibilityDescription('圆角')
          .onSelect((index: number) => {
            this.reviseStyle((style: AppearanceStyle) => { style.radius = index === 0 ? undefined : index - 1; });
          })
        Select(this.options(['间距 · 继承'].concat(RHYTHM_NAMES)))
          .value(`间距 · ${RHYTHM_NAMES[RHYTHM_KEYS.indexOf(this.currentStyle()?.rhythm ?? '')] ?? '继承'}`)
          .constraintSize({ minHeight: QhControl.minTouch })
          .accessibilityDescription('间距')
          .onSelect((index: number) => {
            this.reviseStyle((style: AppearanceStyle) => { style.rhythm = RHYTHM_KEYS[index - 1]; });
          })
      }
      QhTextField({ label: '强调色', value: this.accent, placeholder: '#RRGGBB', dark: this.dark,
        onValueChange: (text: string) => { this.accent = text; } })
      Flex({ wrap: FlexWrap.Wrap }) {
        QhTextButton({ label: '设置强调色', dark: this.dark, isEnabled: validAppearanceAccent(this.accent),
          onTap: () => { this.reviseStyle((style: AppearanceStyle) => { style.accent = this.accent.toUpperCase(); }); } })
        QhTextButton({ label: '强调色恢复继承', dark: this.dark,
          onTap: () => { this.reviseStyle((style: AppearanceStyle) => { style.accent = undefined; }); this.accent = ''; } })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ordersEditor() {
    Column() {
      Text(`${APPEARANCE_SCENES[this.scene].label} · 区块次序`).fontSize(QhType.titleSmallSize)
        .fontColor(qhColors(this.dark).ink)
      ForEach(appearanceOrder(this.draft, this.scene), (slot: string, index: number) => {
        Row() {
          Text(APPEARANCE_SCENES[this.scene].slots[slot]).layoutWeight(1).fontColor(qhColors(this.dark).ink)
          QhIconButton({ icon: 'chevron_up', label: `上移${APPEARANCE_SCENES[this.scene].slots[slot]}`, dark: this.dark,
            isEnabled: index > 0, onTap: () => { this.order(-1, slot); } })
          QhIconButton({ icon: 'chevron_down', label: `下移${APPEARANCE_SCENES[this.scene].slots[slot]}`, dark: this.dark,
            isEnabled: index + 1 < appearanceOrder(this.draft, this.scene).length,
            onTap: () => { this.order(1, slot); } })
        }
        .width('100%')
      }, (slot: string, index: number) => `${index}:${slot}`)
      QhTextButton({ label: '区块次序恢复继承', dark: this.dark, onTap: () => { this.resetOrder(); } })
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
          Column({ space: QhSpacing.xs }) {
            Select(this.options(['全应用'].concat(PAGE_KEYS.map((key: string) => APPEARANCE_PAGES[key]))))
              .value(APPEARANCE_PAGES[this.scope] ?? '全应用')
              .constraintSize({ minHeight: QhControl.minTouch })
              .accessibilityDescription('规则作用域')
              .onSelect((index: number) => { this.changeScope(index); })
            this.layoutEditor()
            this.styleEditor()
            if (appearanceOrder(this.draft, this.scene).length > 0) {
              this.ordersEditor()
            }
          }.width('100%').padding(QhSpacing.sm).alignItems(HorizontalAlign.Start)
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
            QhTextField({ label: '规则文本', value: this.rulesText, placeholder: '粘贴 v2 JSON 或 v1 :root 声明',
              dark: this.dark, multiline: true, onValueChange: (value: string) => { this.rulesText = value; } })
            Flex({ wrap: FlexWrap.Wrap }) {
              QhTextButton({ label: '导入到预览', dark: this.dark, onTap: () => { this.importRules(); } })
              QhTextButton({ label: '导出草稿规则', dark: this.dark, onTap: () => { this.exportRules(); } })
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
        QhTextButton({ label: '预览草稿', dark: this.dark, isEnabled: !this.busy,
          onTap: () => { this.previewOpen = true; } })
        Blank()
        QhButton({ label: '应用', dark: this.dark, isEnabled: this.hasChanges() && !this.busy,
          loading: this.busy, onTap: () => { this.apply(); } })
      }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.md }).backgroundColor(qhColors(this.dark).surface)
    }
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
          .fontSize(QhType.bodySmallSize)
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
    }.width('100%').height('100%')
  }
}
