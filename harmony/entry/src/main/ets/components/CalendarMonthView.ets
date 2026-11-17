import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  buildCalendarMonth,
  CalendarMonthData
} from '../data/CalendarMatrixLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { QhCalendarMonthGrid } from './QhCalendarMonthGrid';
import { QhFloatingActionButton, QhIconButton, QhTextButton } from './QhPrimitives';

@ComponentV2
export struct CalendarMonthView {
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param expandedDate: string = '';
  @Param today: string = '';
  @Param dark: boolean = false;
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onToday: () => void = () => {};
  @Event onCloseExpanded: () => void = () => {};
  @Event onAddTask: (date: string) => void = (date: string) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onSkipTask: (task: Task) => void = (task: Task) => {};

  private monthData(): CalendarMonthData {
    return buildCalendarMonth(this.tasks, this.month, this.selectedDate, this.today);
  }

  @Builder
  monthHeader() {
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
        Text(this.monthData().title)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(this.monthData().subtitle)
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
    .height(48)
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: QhSpacing.xs }) {
        this.monthHeader()
        Column() {
          QhCalendarMonthGrid({
            monthData: this.monthData(),
            categories: this.categories,
            dark: this.dark,
            today: this.today,
            expandedDate: this.expandedDate,
            onSelectDate: (date: string) => {
              this.onSelectDate(date);
            },
            onShiftMonth: (delta: number) => {
              this.onShiftMonth(delta);
            },
            onEditTask: (task: Task) => {
              this.onEditTask(task);
            },
            onToggleTask: (task: Task) => {
              this.onToggleTask(task);
            },
            onSkipTask: (task: Task) => {
              this.onSkipTask(task);
            },
            onAddTask: (date: string) => {
              this.onAddTask(date);
            },
            onCloseExpanded: () => {
              this.onCloseExpanded();
            }
          })
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(qhColors(this.dark).surface)
        .borderRadius(QhRadius.lg)
      }
      .width('100%')
      .height('100%')
      .padding({
        left: QhSpacing.sm,
        right: QhSpacing.sm,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
      if (this.expandedDate.length === 0) {
        QhFloatingActionButton({
          dark: this.dark,
          onTap: () => {
            this.onAddTask(this.selectedDate);
          }
        })
          .margin({
            right: QhSpacing.md,
            bottom: QhSpacing.md
          })
      }
    }
    .width('100%')
    .height('100%')
  }
}
