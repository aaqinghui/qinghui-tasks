// Scene preview for AppearancePage drafts. It renders representative controls per scene
// with resolved roles, not real product pages, and caches QhColors by accent/palette so
// dragging the accent slider does not rebuild palettes every frame. Android mirror:
// appearance/AppearanceDraftPreview.kt.
import { LengthMetrics } from '@kit.ArkUI';
import { APPEARANCE_SCENES } from '../theme/AppearanceCatalog';
import {
  appearanceInlineField, appearanceMatrixSections, appearanceTimelineHourHeight, appearanceYearColumns
} from '../theme/AppearanceLayouts';
import { AppearanceRules, ResolvedAppearancePage } from '../theme/AppearanceRules';
import { QhBorder, QhColors, QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';

const QUADRANTS: string[] = ['立即处理', '安排时间', '尽快清理', '稍后再看'];
const LANES: string[] = ['待处理', '进行中', '已完成'];
const MONTHS: number[] = Array.from({ length: 12 }, (_: Object, index: number) => index + 1);
const DAYS: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];

@ComponentV2
export struct AppearanceDraftPreview {
  @Param scene: string = 'editor';
  @Param order: string[] = [];
  @Param resolved: ResolvedAppearancePage = new ResolvedAppearancePage(new AppearanceRules(), 'editor');
  @Param dark: boolean = false;
  @Param palette: string = 'qinghui';
  @Param largeFont: boolean = false;
  @Local viewportWidth: number = 358;
  private colorsByAccent: Map<string, QhColors> = new Map();

  private colors(role: string): QhColors {
    const accent = this.resolved.role(role).accent;
    const key = `${this.dark}:${this.palette}:${accent}`;
    let colors = this.colorsByAccent.get(key);
    if (colors === undefined) {
      colors = qhColors(this.dark, this.palette, accent);
      // A free-form accent can change many times during a preview session.
      if (this.colorsByAccent.size >= 64) { this.colorsByAccent.clear(); }
      this.colorsByAccent.set(key, colors);
    }
    return colors;
  }

  private layout(key: string): string { return this.resolved.layout(key); }
  private radius(role: string): number { return this.resolved.role(role).radius; }
  private gap(role: string): number { return this.resolved.role(role).gap; }

  private laneColor(): string {
    return this.resolved.role('column').accent.length > 0
      ? this.colors('column').primarySoft : this.colors('column').line;
  }
  private inline(key: string): boolean {
    return appearanceInlineField(this.layout(key), this.viewportWidth, this.largeFont);
  }

  private quadColor(index: number): string {
    const colors = this.colors('quadrant');
    return [colors.redSoft, colors.primarySoft, colors.amberSoft, colors.greenSoft][index];
  }

  private quadAccent(index: number): string {
    const colors = this.colors('quadrant');
    return [colors.highRed, colors.primary, colors.amber, colors.green][index];
  }

  @Builder
  taskCard(title: string, stripe: string) {
    Row({ space: this.gap('card') }) {
      if (stripe !== '') {
        Blank().width(3).height(24).borderRadius(2).backgroundColor(stripe)
      }
      Text(title)
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(this.colors('card').ink)
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding(this.gap('card'))
    .backgroundColor(this.colors('card').surface)
    .borderRadius(this.radius('card'))
  }

  @Builder
  label(value: string, role: string, selected: boolean = false) {
    Text(value)
      .fontSize(QhType.labelLargeSize)
      .fontColor(selected ? this.colors(role).primary : this.colors(role).ink)
      .padding(this.gap(role))
  }

  @Builder
  action(label: string, primary: boolean, wide: boolean = false) {
    Text(label)
      .width(wide ? '100%' : undefined)
      .constraintSize({ minHeight: QhControl.minTouch })
      .textAlign(TextAlign.Center)
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(primary ? this.colors('button').onPrimary : this.colors('button').primary)
      .backgroundColor(primary ? this.colors('button').primary : this.colors('button').primarySoft)
      .borderRadius(this.radius('button'))
      .padding({ left: this.gap('button'), right: this.gap('button') })
  }

  @Builder
  labeledRow(label: string, role: string, selected: boolean = false) {
    Row() {
      this.label(label, role, selected)
      if (selected) {
        Blank()
        QhIcon({ name: 'check', color: this.colors(role).primary, iconSize: QhControl.iconSm })
      }
    }
    .width('100%')
    .borderRadius(this.radius(role))
    .backgroundColor(selected ? this.colors(role).primarySoft : this.colors(role).canvas)
    .padding({ right: QhSpacing.xs })
  }

  @Builder
  slots() {
    ForEach(this.order, (key: string) => {
      this.labeledRow(APPEARANCE_SCENES[this.scene].slots[key], 'row')
    }, (key: string, index: number) => `${index}:${key}`)
  }

  @Builder
  matrix() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(this.gap('quadrant')),
      cross: LengthMetrics.vp(this.gap('quadrant')) } }) {
      ForEach(QUADRANTS, (label: string, index: number) => {
        Column({ space: QhSpacing.xxs }) {
          Text(label).fontSize(QhType.titleSmallSize).fontWeight(QhWeights.semibold)
            .fontColor(this.colors('quadrant').ink)
          if (index === 0) { this.taskCard('校对日程', this.quadAccent(index)) }
          else { this.label('暂无任务', 'empty') }
        }
        .width(appearanceMatrixSections(this.layout('matrix'), this.viewportWidth, this.largeFont) ? '100%' : '47%')
        .padding(this.gap('quadrant'))
        .backgroundColor(this.quadColor(index))
        .borderRadius(this.radius('quadrant'))
        .alignItems(HorizontalAlign.Start)
      }, (label: string) => label)
    }
    .width('100%')
  }

  @Builder
  lanes() {
    Scroll() {
      Flex({ direction: this.layout('board') === 'sections' ? FlexDirection.Column : FlexDirection.Row,
        space: { main: LengthMetrics.vp(this.gap('column')) } }) {
        ForEach(LANES, (label: string, index: number) => {
          Column() {
            this.label(label, 'column', true)
            if (index === 1) { this.taskCard('整理记录', '') }
            else { this.label('暂无任务', 'empty') }
          }
          .width(this.layout('board') === 'sections' ? '100%' : 126)
          .padding(this.gap('column'))
          .borderRadius(this.radius('column'))
          .backgroundColor(this.laneColor())
        }, (label: string) => label)
      }
      .width(this.layout('board') === 'sections' ? '100%' : undefined)
    }
    .width('100%')
    .scrollable(this.layout('board') === 'sections' ? ScrollDirection.None : ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  year() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
      ForEach(MONTHS, (month: number) => {
        Column() {
          this.label(`${month} 月`, 'date', month === 1)
          Text('· · · · ·').fontColor(this.colors('date').primary).fontSize(QhType.labelMediumSize)
        }
        .width(appearanceYearColumns(this.layout('month'), this.viewportWidth, this.largeFont) === 2 ? '48%' : '31%')
        .padding(QhSpacing.xxs)
        .margin({ bottom: QhSpacing.xxs })
        .borderRadius(this.radius('card'))
        .backgroundColor(month === 1 ? this.colors('date').primarySoft : this.colors('card').canvas)
      }, (month: number) => `${month}`)
    }
    .width('100%')
  }

  @Builder
  dateGrid() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(DAYS, (day: number) => {
        Text(`${day}`)
          .width('14.28%')
          .height(40)
          .textAlign(this.layout('month') === 'left' ? TextAlign.Start : TextAlign.Center)
          .padding({ left: this.layout('month') === 'left' ? QhSpacing.xxs : 0 })
          .fontSize(QhType.labelLargeSize)
          .fontColor(day === 5 ? this.colors('date').onPrimary : this.colors('date').ink)
          .backgroundColor(day === 5 ? this.colors('date').primary : this.colors('date').transparent)
          .borderRadius(this.radius('date'))
      }, (day: number) => `${day}`)
    }
    .width('100%')
  }

  @Builder
  search() {
    Flex({ direction: this.inline('search') ? FlexDirection.Row : FlexDirection.Column,
      space: { main: LengthMetrics.vp(QhSpacing.xxs) } }) {
      Text('查找例会')
        .width(this.inline('search') ? undefined : '100%')
        .layoutWeight(this.inline('search') ? 1 : 0)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(this.colors('input').ink)
        .backgroundColor(this.colors('input').canvas)
        .padding(this.gap('input'))
        .borderRadius(this.radius('input'))
      Row() {
        this.label('当前范围', 'segment')
        this.label('全部清单 ✓', 'segment', true)
      }
      .backgroundColor(this.colors('segment').primarySoft)
      .borderRadius(this.radius('segment'))
    }
    .width('100%')
    ForEach(this.order, (slot: string) => {
      this.labeledRow(slot === 'group1' ? '任务 · 整理例会提纲' : '标签 · #例会', 'row')
    }, (slot: string) => slot)
    this.labeledRow('清单 · 项目例会', 'row')
  }

  @Builder
  menu() {
    Stack({ alignContent: this.layout('menupos') === 'anchor' ? Alignment.TopEnd : Alignment.Bottom }) {
      Row() {
        Blank()
        QhIcon({ name: 'more_vertical', color: this.colors('icon').primary, iconSize: QhControl.iconMd })
      }
      .width('100%')
      .height(42)
      .align(Alignment.TopEnd)
      Column() {
        if (this.layout('menupos') === 'bottom') {
          Blank().width(36).height(4).borderRadius(2).backgroundColor(this.colors('menu').line)
        }
        this.labeledRow(this.scene === 'caldisplay' ? '‹ 视图与显示' :
          (this.scene === 'calmenu' ? '回到今天' : '多选任务'), 'menu')
        this.labeledRow(this.scene === 'caldisplay' ? '日程月历' :
          (this.scene === 'calmenu' ? '视图与显示 ›' : '排序方式 ›'), 'menu', this.scene === 'caldisplay')
      }
      .width(this.layout('menupos') === 'anchor' ? '72%' : '100%')
      .padding(this.gap('menu'))
      .borderRadius(this.radius('menu'))
      .backgroundColor(this.colors('menu').surface)
      .margin({ top: this.layout('menupos') === 'anchor' ? 40 : 0 })
    }
    .width('100%')
    .constraintSize({ minHeight: this.layout('menupos') === 'anchor' ? 158 : 186 })
    .padding(QhSpacing.xxs)
    .backgroundColor(this.layout('menupos') === 'anchor' ? this.colors('menu').canvas : this.colors('menu').shadowMedium)
  }

  @Builder
  confirmation() {
    Column({ space: this.gap('dialog') }) {
      this.label('删除示例任务？', 'dialog')
      Flex({ direction: this.layout('dialog') === 'stack' ? FlexDirection.ColumnReverse : FlexDirection.Row,
        space: { main: LengthMetrics.vp(this.gap('dialog')) } }) {
        this.action('取消', false, this.layout('dialog') === 'stack')
        this.action('删除', true, this.layout('dialog') === 'stack')
      }
      .width('100%')
    }
    .width('100%')
    .padding(this.gap('dialog'))
    .borderRadius(this.radius('dialog'))
    .backgroundColor(this.colors('dialog').canvas)
  }

  @Builder
  quick() {
    Column({ space: this.gap('sheet') }) {
      this.labeledRow('例如：明早整理例会提纲', 'input')
      Flex({ direction: this.inline('quick') ? FlexDirection.Row : FlexDirection.Column,
        space: { main: LengthMetrics.vp(this.gap('sheet')) } }) {
        Row({ space: QhSpacing.xxs }) {
          QhIcon({ name: 'calendar', color: this.colors('icon').primary, iconSize: QhControl.iconMd })
          QhIcon({ name: 'tag', color: this.colors('icon').primary, iconSize: QhControl.iconMd })
          QhIcon({ name: 'checklist', color: this.colors('icon').primary, iconSize: QhControl.iconMd })
        }
        .constraintSize({ minHeight: QhControl.minTouch })
        .layoutWeight(this.inline('quick') ? 1 : 0)
        this.action('添加任务', true, !this.inline('quick'))
      }
      .width('100%')
    }
    .width('100%')
    .padding(this.gap('sheet'))
    .borderRadius(this.radius('sheet'))
    .backgroundColor(this.colors('sheet').canvas)
  }

  @Builder
  optionGroup(label: string) {
    this.label(label, 'heading')
    Flex({ direction: this.layout('options') === 'rows' ? FlexDirection.Column : FlexDirection.Row,
      wrap: FlexWrap.Wrap }) {
      this.label('全部 ✓', 'chip', true)
      this.label(label === '优先级' ? '高优先级' : '项目例会', 'chip')
    }
    .width('100%')
    .backgroundColor(this.colors('sheet').canvas)
    .borderRadius(this.radius('sheet'))
  }

  @Builder
  timeline() {
    Column() {
      ForEach(['09:00', '10:00', '11:00'], (hour: string) => {
        Row() {
          this.label(hour, 'time')
          if (hour === '10:00') {
            this.labeledRow('设计评审', 'event', true)
          }
        }
        .width('100%')
        .height(appearanceTimelineHourHeight(this.layout('timeline')))
        .border({ width: { bottom: QhBorder.hairline }, color: this.colors('time').line })
      }, (hour: string) => hour)
    }
    .width('100%')
    .borderRadius(this.radius('time'))
    .backgroundColor(this.colors('time').canvas)
  }

  @Builder
  bottomNav() {
    Row({ space: QhSpacing.xxs }) {
      ForEach(['任务', '矩阵', '日历'], (label: string, index: number) => {
        Flex({ direction: this.layout('nav') === 'inline' && !this.largeFont ? FlexDirection.Row : FlexDirection.Column,
          alignItems: ItemAlign.Center, justifyContent: FlexAlign.Center }) {
          QhIcon({ name: ['list', 'matrix', 'calendar'][index], color: this.colors('nav').primary,
            iconSize: QhControl.iconSm })
          Text(label).fontSize(QhType.labelMediumSize).fontColor(this.colors('nav').ink).margin(QhSpacing.xxs)
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: QhControl.minTouch })
        .borderRadius(this.radius('nav'))
        .backgroundColor(index === 0 ? this.colors('nav').primarySoft : this.colors('nav').canvas)
      }, (label: string) => label)
    }
    .width('100%')
  }

  build() {
    Column({ space: this.gap('card') }) {
      Text(APPEARANCE_SCENES[this.scene].label)
        .width('100%')
        .fontSize(QhType.titleMediumSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.colors('top').ink)
        .padding(this.gap('top'))
        .borderRadius(this.radius('top'))
        .textAlign(this.layout('title') === 'centre' ? TextAlign.Center : TextAlign.Start)
      if (this.scene === 'matrix') {
        this.matrix()
      } else if (this.scene === 'board') {
        this.lanes()
      } else if (this.scene === 'year') {
        this.year()
      } else if (this.scene === 'search') {
        this.search()
      } else if (['menu', 'todaymenu', 'calmenu', 'caldisplay'].indexOf(this.scene) >= 0) {
        this.menu()
      } else if (this.scene === 'quick') {
        this.quick()
      } else if (this.scene === 'confirm') {
        this.confirmation()
      } else if (this.scene === 'timeline') {
        this.timeline()
      } else if (this.scene === 'filter') {
        ForEach(this.order, (slot: string) => {
          this.optionGroup(APPEARANCE_SCENES.filter.slots[slot])
        }, (slot: string) => slot)
      } else if (this.scene === 'calendar' || this.scene === 'date') {
        if (this.scene === 'date') {
          this.dateGrid()
          this.action('确定日期', true)
        } else {
          ForEach(this.order, (slot: string) => {
            if (slot === 'grid') { this.dateGrid() }
            else { this.labeledRow('本月 · 2 项日程', 'heading') }
          }, (slot: string) => slot)
        }
      } else if (this.scene === 'time') {
        this.labeledRow('08   09   10    :    00   15   30', 'time', true)
        this.action('确定时间', true)
      } else if (this.scene === 'repeat') {
        this.optionGroup('重复频率')
        this.labeledRow('每周 · 星期三', 'chip', true)
        this.action('保存重复规则', true)
      } else if (this.scene === 'editor') {
        if (this.layout('actions') === 'top') { this.action('保存任务', true) }
        this.labeledRow('整理例会提纲', 'input')
        this.slots()
        if (this.layout('actions') === 'bottom') { this.action('保存任务', true) }
      } else {
        this.slots()
      }
      if (['today', 'work', 'matrix', 'calendar', 'inbox', 'upcoming'].indexOf(this.scene) >= 0) {
        this.bottomNav()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.gap('card'))
    .borderRadius(this.radius(this.scene === 'widget' ? 'widget' : this.scene === 'drawer' ? 'drawer' : 'card'))
    .backgroundColor(this.colors('card').surface)
    .onAreaChange((_old: Area, area: Area) => { this.viewportWidth = Number(area.width); })
  }
}
