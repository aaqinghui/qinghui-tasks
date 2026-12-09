import { AgentToolCatalog, AgentToolInfo } from '../agent/AgentSettingsModels';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhTopBar } from './QhNavigation';
import { QhSwitch, QhTextButton } from './QhPrimitives';
import { QhSettingsSurface } from './QhSettings';

/** Tool availability page; every toggle saves immediately through the page host. */
@ComponentV2
export struct AgentToolSettingsPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param enabledTools: string[] = [];
  @Event onBack: () => void = () => {};
  @Event onToggle: (name: string, checked: boolean) => void = (_name: string, _checked: boolean) => {};
  @Event onSetAll: (checked: boolean) => void = (_checked: boolean) => {};
  @Local local: string[] = [];

  aboutToAppear(): void {
    this.local = this.enabledTools.slice();
  }

  @Monitor('enabledTools')
  syncEnabled(): void {
    this.local = this.enabledTools.slice();
  }

  private toggle(name: string, checked: boolean): void {
    if (checked) {
      if (this.local.indexOf(name) < 0) {
        this.local = [...this.local, name];
      }
    } else {
      this.local = this.local.filter((item: string) => item !== name);
    }
    this.onToggle(name, checked);
  }

  private setAll(checked: boolean): void {
    this.local = checked ? AgentToolCatalog.names() : [];
    this.onSetAll(checked);
  }

  @Builder
  header() {
    Column() {
      QhTopBar({
        title: '工具管理',
        dark: this.dark,
        showBack: true,
        showBrand: false,
        showSearch: false,
        showMore: false,
        boldTitle: true,
        showDivider: false,
        onBack: () => { this.onBack(); }
      })
    }
    .width('100%')
    .padding({ top: this.topInset })
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  toolRow(tool: AgentToolInfo) {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Row() {
        Column({ space: 2 }) {
          Row({ space: QhSpacing.xs }) {
            Text(tool.label)
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(tool.write ? '写入前确认' : '读取')
              .fontSize(QhType.labelMediumSize)
              .fontColor(tool.write ? qhColors(this.dark).amber : qhColors(this.dark).muted)
          }
          Text(tool.description)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
        .layoutWeight(1)
        .padding({ right: QhSpacing.sm })
        .alignItems(HorizontalAlign.Start)
        QhSwitch({
          checked: this.local.indexOf(tool.name) >= 0,
          dark: this.dark,
          onCheckedChange: (checked: boolean) => { this.toggle(tool.name, checked); }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 64 })
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
      .alignItems(VerticalAlign.Center)
      .onClick(() => { this.toggle(tool.name, this.local.indexOf(tool.name) < 0); })
      .accessibilityGroup(true)
      .accessibilityText(`${tool.label}，${tool.write ? '写入前确认' : '读取'}`)
      .accessibilityChecked(this.local.indexOf(tool.name) >= 0)
    }
  }

  build() {
    QhAssistantPage({ dark: this.dark }) {
      Column() {
      this.header()
      Scroll() {
        Column({ space: QhSpacing.xs }) {
          Column({ space: QhSpacing.xs }) {
            Text('读取类工具自动执行；写入类工具每次执行前都会请求确认。')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
            Row() {
              Text(`已开启 ${this.local.length}/${AgentToolCatalog.tools().length}`)
                .layoutWeight(1)
                .fontSize(QhType.labelLargeSize)
                .fontColor(qhColors(this.dark).mutedStrong)
              QhTextButton({
                label: '全部开启',
                dark: this.dark,
                onTap: () => { this.setAll(true); }
              })
              QhTextButton({
                label: '全部关闭',
                dark: this.dark,
                onTap: () => { this.setAll(false); }
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs, top: QhSpacing.xs })
          .alignItems(HorizontalAlign.Start)
          ForEach(AgentToolCatalog.tools(), (tool: AgentToolInfo) => {
            this.toolRow(tool)
          }, (tool: AgentToolInfo) => tool.name)
          Row().height(QhSpacing.xl)
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs,
          bottom: this.bottomInset + QhSpacing.lg })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
    }
  }
}
