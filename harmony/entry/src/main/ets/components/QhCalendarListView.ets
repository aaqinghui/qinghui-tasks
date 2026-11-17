import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { monthLabel } from '../data/CalendarMatrixLogic';
import {
  buildCalendarListGroups,
  CalendarListGroup
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { QhEmptyState } from './QhBusiness';
import {
  QhFloatingActionButton,
  QhIconButton,
  QhTextButton
} from './QhPrimitives';
import { QhTaskRow } from './QhTaskRow';

@ComponentV2
export struct QhCalendarListView {
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;

  private groups(): CalendarListGroup[] {
    return buildCalendarListGroups(this.tasks, this.month, this.categoryId);
  }

  private totalTasks(): number {
    const groups = this.groups();
    let count = 0;
    for (let index = 0; index < groups.length; index += 1) {
      count += groups[index].tasks.length;
    }
    return count;
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftMonth(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  header() {
    Row({ space: QhSpacing.xs }) {
      QhIconButton({
        icon: 'chevron_left',
        label: '上个月',
        dark: this.dark,
        onTap: () => {
          this.onShiftMonth(-1);
        }
      })
      Column({ space: 1 }) {
        Text(monthLabel(this.month))
          .fontSize(QhType.titleLargeSize)
          .minFontSize(13)
          .maxFontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(this.totalTasks() === 0 ? '本月暂无任务' : `本月 ${this.totalTasks()} 项日程`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      QhTextButton({
        label: '今天',
        dark: this.dark,
        onTap: () => {
          this.onToday();
        }
      })
      QhIconButton({
        icon: 'chevron_right',
        label: '下个月',
        dark: this.dark,
        onTap: () => {
          this.onShiftMonth(1);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  groupCard(group: CalendarListGroup) {
    Column() {
      Row() {
        Text(group.label)
          .layoutWeight(1)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(`${group.tasks.length}`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .width('100%')
      .constraintSize({ minHeight: 40 })
      .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
      ForEach(group.tasks, (task: Task, index: number) => {
        QhTaskRow({
          task: task,
          categories: this.categories,
          today: this.today,
          dark: this.dark,
          showDivider: index < group.tasks.length - 1,
          repeatActionLabel: task.repeatInstanceDate.length > 0 ? '跳过' : '',
          onToggle: () => {
            this.onToggleTask(task);
          },
          onTap: () => {
            this.onEditTask(task);
          },
          onRepeatAction: () => {
            this.onSkipTask(task);
          }
        })
      }, (task: Task) => `list-${group.date}-${task.id}-${task.completed}-${task.updatedAt}`)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.lg)
    .clip(true)
  }

  @Builder
  listBody() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        ForEach(this.groups(), (group: CalendarListGroup) => {
          this.groupCard(group)
        }, (group: CalendarListGroup) => group.date)
        Row().height(96)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.groups().length === 0 ? FlexAlign.Center : FlexAlign.Start)
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.sm,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: QhSpacing.xs }) {
        this.header()
        if (this.groups().length === 0) {
          Column() {
            QhEmptyState({
              dark: this.dark,
              title: '这个月没有安排',
              body: '切换月份，或为选中的日期添加一项日程。',
              iconKind: 'event_note',
              emptyHeight: 260
            })
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            this.listBody()
          }
          .layoutWeight(1)
          .width('100%')
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
      .translate({ x: this.swipeOffset })
      .animation({ duration: this.swipeActive ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
      QhFloatingActionButton({
        dark: this.dark,
        onTap: () => {
          this.onAddTask(this.selectedDate);
        }
      })
        .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => {
          this.swipeActive = true;
        })
        .onActionUpdate((event: GestureEvent) => {
          this.swipeOffset = event.offsetX;
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(event.offsetX);
        })
        .onActionCancel(() => {
          this.swipeActive = false;
          this.swipeOffset = 0;
        })
    )
  }
}
