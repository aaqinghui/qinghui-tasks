import { requestQhFocus } from './QhFocus';
import { appearanceInlineField } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhSpacing, qhColors } from '../theme/QinghuiTheme';
import { QhChip, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhInlineSearchBar {
  @Provider('qhAppearancePage') appearancePage: string = 'search';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param global: boolean = true;
  @Param query: string = '';
  @Param calendar: boolean = false;
  @Local searchWidth: number = 390;
  @Event onQueryChange: (value: string) => void = (value: string) => {};
  @Event onScopeChange: (global: boolean) => void = (global: boolean) => {};
  aboutToAppear(): void {
    if (this.query.length === 0) { requestQhFocus(this.getUIContext(), 'qh-inline-search-input'); }
  }

  private inlineScope(): boolean {
    return appearanceInlineField(qhAppearance('search').layout('search'), this.searchWidth, this.largeFont);
  }

  @Builder
  searchField() {
    QhTextField({
      focusId: 'qh-inline-search-input', value: this.query,
      placeholder: this.global ? '搜索任务、清单或标签' :
        (!this.calendar ? '搜索标题或描述' : '搜索任务或外部日程'),
      dark: this.dark,
      onValueChange: (value: string) => {
        this.onQueryChange(value);
      }
    })
  }

  @Builder
  scopePicker(inline: boolean) {
    Row({ space: QhSpacing.xs }) {
      QhChip({
        label: '当前范围', selected: !this.global, dark: this.dark, outlined: false,
        onTap: () => { this.onScopeChange(false); }
      }).layoutWeight(1)
      QhChip({
        label: '全部清单', selected: this.global, dark: this.dark, outlined: false,
        onTap: () => { this.onScopeChange(true); }
      }).layoutWeight(1)
    }
    .width(inline ? undefined : '100%')
    .layoutWeight(inline ? 1 : 0)
    .borderRadius(qhRole('search', 'segment').radius)
    .backgroundColor(qhRole('search', 'segment').accent === '' ? qhColors(this.dark).canvas :
      qhRoleColors(this.dark, 'search', 'segment').primarySoft)
    .padding(QhSpacing.xxs)
  }

  build() {
    Column({ space: QhSpacing.xs }) {
      if (this.inlineScope()) {
        Row({ space: QhSpacing.xs }) {
          Column() { this.searchField() }.layoutWeight(1)
          this.scopePicker(true)
        }.width('100%')
      } else {
        this.searchField()
        this.scopePicker(false)
      }
    }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.md, bottom: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).surface).onAreaChange((_old: Area, area: Area) => { this.searchWidth = Number(area.width); })
  }
}
