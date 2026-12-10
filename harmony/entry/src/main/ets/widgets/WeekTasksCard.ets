// ArkUI form card for the five-day week widget. The projection has already
// resolved covering tasks, ordering, overflow counts and overlap flags, so the
// card only renders and routes taps. Every tap opens EntryAbility with a
// qh_form_* parameter; there is no in-card completion action.
// Android counterpart: WeekCalendarWidgetProvider.
import { TaskFormAppearance, decodeTaskFormAppearance } from '../forms/TaskFormAppearance';
import {
  TASK_FORM_ACTION_CALENDAR,
  TASK_FORM_ACTION_QUICK_ADD,
  TASK_FORM_ACTION_TASK,
  TASK_FORM_SOURCE_WEEK_CALENDAR
} from '../forms/TaskFormProjection';
import {
  decodeWeekFormSnapshot,
  WeekFormDay,
  WeekFormSnapshot,
  WeekFormTask
} from '../forms/WeekFormProjection';
import { QhType } from '../theme/QinghuiTheme';

const ABILITY_NAME: string = 'EntryAbility';
const localStorage = new LocalStorage();

interface WeekCardActionParams {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_date?: string;
}

interface WeekCardTaskActionParams {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_task_id: string;
  qh_form_occurrence_date: string;
  qh_form_date: string;
}

@Entry(localStorage)
@Component
struct WeekTasksCard {
  @LocalStorageProp('snapshotJson') @Watch('onSnapshotChanged')
  snapshotJson: string = '';
  @LocalStorageProp('appearanceJson') @Watch('onAppearanceChanged')
  appearanceJson: string = '';
  @State appearance: TaskFormAppearance = new TaskFormAppearance();
  @State snapshot: WeekFormSnapshot = new WeekFormSnapshot();

  aboutToAppear(): void {
    this.applySnapshot();
    this.onAppearanceChanged();
  }

  onSnapshotChanged(): void {
    this.applySnapshot();
  }

  onAppearanceChanged(): void {
    this.appearance = decodeTaskFormAppearance(this.appearanceJson);
  }

  private applySnapshot(): void {
    this.snapshot = decodeWeekFormSnapshot(this.snapshotJson);
  }

  private color(value: string | undefined, fallback: Resource): ResourceColor {
    return value !== undefined && value.length > 0 ? value : fallback;
  }

  private openCalendar(day?: WeekFormDay): void {
    const params: WeekCardActionParams = {
      qh_form_action: TASK_FORM_ACTION_CALENDAR,
      qh_form_source: TASK_FORM_SOURCE_WEEK_CALENDAR
    };
    if (day !== undefined) {
      params.qh_form_date = day.date;
    }
    postCardAction(this, {
      action: 'router',
      abilityName: ABILITY_NAME,
      params: params
    });
  }

  private openQuickAdd(): void {
    const params: WeekCardActionParams = {
      qh_form_action: TASK_FORM_ACTION_QUICK_ADD,
      qh_form_source: TASK_FORM_SOURCE_WEEK_CALENDAR
    };
    postCardAction(this, {
      action: 'router',
      abilityName: ABILITY_NAME,
      params: params
    });
  }

  private openTask(day: WeekFormDay, item: WeekFormTask): void {
    const params: WeekCardTaskActionParams = {
      qh_form_action: TASK_FORM_ACTION_TASK,
      qh_form_source: TASK_FORM_SOURCE_WEEK_CALENDAR,
      qh_form_task_id: item.taskId,
      qh_form_occurrence_date: item.occurrenceDate,
      qh_form_date: day.date
    };
    postCardAction(this, {
      action: 'router',
      abilityName: ABILITY_NAME,
      params: params
    });
  }

  @Builder
  addButton() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(28)
          .height(28)
          .borderRadius(14)
          .border({
            width: 1.5,
            color: this.color(this.appearance.action, $r('app.color.qh_form_primary'))
          })
          .backgroundColor('#00000000')
        Row({ space: 2 }) {
          Row().width(1.5).height(4).borderRadius(1)
            .backgroundColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
          Row().width(1.5).height(8).borderRadius(1)
            .backgroundColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
          Row().width(1.5).height(11).borderRadius(1)
            .backgroundColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
          Row().width(1.5).height(6).borderRadius(1)
            .backgroundColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
        }
        .height(14)
        .alignItems(VerticalAlign.Bottom)
      }
      .width(32)
      .height(32)
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(12)
          .height(12)
          .borderRadius(6)
          .backgroundColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
        Text('+')
          .fontSize(9)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.appearance.onAction.length > 0 ? this.appearance.onAction : '#FFFFFF')
      }
      .width(14)
      .height(14)
      .position({ x: 24, y: 24 })
    }
    .width(48)
    .height(48)
    .margin({ right: 8, bottom: 8 })
    .accessibilityText('快速添加任务')
    .onClick(() => {
      this.openQuickAdd();
    })
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  @Builder
  dayHeader(day: WeekFormDay) {
    Column({ space: 1 }) {
      Text(day.label)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(day.isToday
          ? this.color(this.appearance.danger, $r('app.color.qh_form_danger'))
          : this.color(this.appearance.mutedStrong, $r('app.color.qh_form_muted_strong')))
        .maxLines(1)
      Text(day.dateLabel)
        .fontSize(QhType.headlineSize)
        .lineHeight(QhType.headlineLine)
        .fontWeight(FontWeight.Bold)
        .fontColor(day.isToday
          ? this.color(this.appearance.danger, $r('app.color.qh_form_danger'))
          : this.color(this.appearance.ink, $r('app.color.qh_form_ink')))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(48)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.openCalendar(day);
    })
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .accessibilityText(`${day.label} ${day.dateLabel}`)
  }

  @Builder
  gridRows() {
    Column() {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7], (index: number) => {
        Row()
          .width('100%')
          .layoutWeight(1)
          .border({
            width: { bottom: 1, right: 1 },
            color: this.color(this.appearance.line, $r('app.color.qh_form_line'))
          })
      }, (index: number) => `week-grid-${index}`)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  taskSlot(day: WeekFormDay, item: WeekFormTask | undefined, compact: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (item !== undefined) {
        Column({ space: 1 }) {
          Text(item.title)
            .width('100%')
            .fontSize(compact ? QhType.labelMediumSize : QhType.labelLargeSize)
            .lineHeight(compact ? QhType.labelMediumLine : QhType.labelLargeLine)
            .fontColor(this.color(this.appearance.ink, $r('app.color.qh_form_ink')))
            .maxLines(compact ? 1 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.overlapping ? `${item.timeLabel} · 重叠` : item.timeLabel)
            .width('100%')
            .fontSize(compact ? 9 : QhType.labelMediumSize)
            .lineHeight(compact ? 11 : QhType.labelMediumLine)
            .fontColor(item.overlapping
              ? this.color(this.appearance.danger, $r('app.color.qh_form_danger'))
              : this.color(this.appearance.mutedStrong, $r('app.color.qh_form_muted_strong')))
            .maxLines(1)
        }
        .width('100%')
        .height('100%')
        .padding(4)
        .borderRadius(this.appearance.eventRadius)
        .backgroundColor(this.color(this.appearance.event, $r('app.color.qh_form_primary_soft')))
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.openTask(day, item);
        })
        .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
        .accessibilityText(`${item.title}，${item.timeLabel}${item.overlapping ? '，时间重叠' : ''}`)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding(1)
  }

  private visibleSlots(day: WeekFormDay): number {
    // Rows grow with the busiest day up to four; extra tasks become the +N
    // affordance that opens the calendar.
    return Math.max(2, Math.min(4, day.tasks.length));
  }

  private dayKey(day: WeekFormDay): string {
    // Include rendered fields in the identity so a binding refresh rebuilds
    // rows instead of reusing a cached node with the previous day's text.
    const tasks = day.tasks.map((item: WeekFormTask) =>
      `${item.key}|${item.title}|${item.timeLabel}|${item.overlapping}`).join(',');
    return `${day.date}|${day.isToday}|${day.overflowCount}|${tasks}`;
  }

  @Builder
  dayColumn(day: WeekFormDay) {
    Column() {
      this.dayHeader(day)
      Stack({ alignContent: Alignment.TopStart }) {
        this.gridRows()
        Column() {
          ForEach([0, 1, 2, 3].slice(0, this.visibleSlots(day)), (slot: number) => {
            this.taskSlot(day, day.tasks[slot], this.visibleSlots(day) >= 3)
          }, (slot: number) => {
            const task = day.tasks[slot];
            return `week-task-${day.date}-${slot}-${task === undefined
              ? 'empty'
              : `${task.key}|${task.title}|${task.timeLabel}|${task.overlapping}`}`;
          })
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .layoutWeight(1)
      if (day.overflowCount > 0) {
        Text(`+${day.overflowCount}`)
          .width('100%')
          .height(14)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(14)
          .fontColor(this.color(this.appearance.mutedStrong, $r('app.color.qh_form_muted_strong')))
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.openCalendar(day);
          })
          .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
      }
    }
    .layoutWeight(1)
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column()
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.openCalendar();
        })
      Column() {
        Row() {
          ForEach(this.snapshot.days, (day: WeekFormDay) => {
            this.dayColumn(day)
          }, (day: WeekFormDay) => `week-day-${this.dayKey(day)}`)
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .padding(this.appearance.gap)
      .hitTestBehavior(HitTestMode.None)

      this.addButton()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.color(this.appearance.surface, $r('app.color.qh_form_surface')))
    .borderRadius(this.appearance.radius)
    .clip(true)
  }
}
