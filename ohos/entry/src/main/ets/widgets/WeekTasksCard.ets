const weekLocalStorage = new LocalStorage();
const WEEK_ABILITY_NAME = 'EntryAbility';

class WeekTask {
  taskId: string = '';
  occurrenceDate: string = '';
  title: string = '';
  timeLabel: string = '';
  overlapping: boolean = false;
}

class WeekDay {
  isoDate: string = '';
  dayLabel: string = '';
  dateLabel: string = '';
  totalCount: number = 0;
  tasks: WeekTask[] = [];
}

class WeekSnapshot {
  weekDays: WeekDay[] = [];
  dataSpaceId: string = '';
  writerGeneration: number = 0;
}

interface CalendarAction {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_date?: string;
}

interface WeekTaskAction {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_task_id: string;
  qh_form_occurrence_date: string;
  qh_form_date: string;
  qh_data_space_id: string;
  qh_writer_generation: number;
}

@Entry(weekLocalStorage)
@Component
struct WeekTasksCard {
  @LocalStorageProp('snapshotJson') @Watch('applySnapshot') snapshotJson: string = '';
  @State snapshot: WeekSnapshot = new WeekSnapshot();

  aboutToAppear(): void {
    this.applySnapshot();
  }

  applySnapshot(): void {
    if (this.snapshotJson.length === 0) {
      this.snapshot = new WeekSnapshot();
      return;
    }
    try {
      this.snapshot = JSON.parse(this.snapshotJson) as WeekSnapshot;
      if (!Array.isArray(this.snapshot.weekDays)) this.snapshot.weekDays = [];
    } catch (error) {
      this.snapshot = new WeekSnapshot();
    }
  }

  private openCalendar(day?: WeekDay): void {
    const params: CalendarAction = {
      qh_form_action: 'calendar',
      qh_form_source: 'week'
    };
    if (day !== undefined && day.isoDate.length > 0) {
      params.qh_form_date = day.isoDate;
    }
    postCardAction(this, {
      action: 'router',
      abilityName: WEEK_ABILITY_NAME,
      params: params
    });
  }

  private openQuickAdd(): void {
    const params: CalendarAction = {
      qh_form_action: 'quick_add',
      qh_form_source: 'week'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: WEEK_ABILITY_NAME,
      params: params
    });
  }

  private openTask(day: WeekDay, item: WeekTask): void {
    const params: WeekTaskAction = {
      qh_form_action: 'task',
      qh_form_source: 'week',
      qh_form_task_id: item.taskId,
      qh_form_occurrence_date: item.occurrenceDate,
      qh_form_date: day.isoDate,
      qh_data_space_id: this.snapshot.dataSpaceId,
      qh_writer_generation: this.snapshot.writerGeneration
    };
    postCardAction(this, {
      action: 'router',
      abilityName: WEEK_ABILITY_NAME,
      params: params
    });
  }

  @Builder
  dayColumn(day: WeekDay) {
    Column({ space: 2 }) {
      Column({ space: 1 }) {
        Text(day.dayLabel)
          .fontSize(10)
          .fontColor(day.dayLabel === '今天'
            ? $r('app.color.qh_form_primary')
            : $r('app.color.qh_form_muted'))
          .maxLines(1)
        Text(day.dateLabel)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.qh_form_ink'))
          .maxLines(1)
      }
      .width('100%')
      .height(42)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.openCalendar(day);
      })
      .accessibilityText(`${day.dayLabel} ${day.dateLabel}`)

      ForEach(
        day.tasks.slice(0, 4),
        (item: WeekTask) => {
          Column({ space: 1 }) {
            Text(item.title)
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.qh_form_ink'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            Text(item.timeLabel)
              .fontSize(8)
              .fontColor(item.overlapping
                ? $r('app.color.qh_form_primary')
                : $r('app.color.qh_form_muted'))
              .maxLines(1)
              .width('100%')
          }
          .padding(3)
          .margin({ top: 2 })
          .borderRadius(2)
          .backgroundColor($r('app.color.qh_form_task'))
          .width('100%')
          .onClick(() => {
            this.openTask(day, item);
          })
          .accessibilityText(`${item.title}，${item.timeLabel}` +
            (item.overlapping ? '，时间重叠' : ''))
        },
        (item: WeekTask) => `${item.taskId}:${item.occurrenceDate}`
      )
      if (day.totalCount > day.tasks.length && day.tasks.length >= 4) {
        Text(`+${day.totalCount - 4}`)
          .fontSize(10)
          .fontColor($r('app.color.qh_form_muted'))
          .onClick(() => {
            this.openCalendar(day);
          })
      }
      Blank()
    }
    .width('20%')
    .height('100%')
    .padding({ left: 1, right: 1 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.openCalendar();
        })
      Column({ space: 6 }) {
        Row() {
          Text('清辉周历')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.qh_form_ink'))
            .layoutWeight(1)
          Text('+')
            .width(30)
            .height(30)
            .fontSize(20)
            .textAlign(TextAlign.Center)
            .fontColor($r('app.color.qh_form_on_primary'))
            .backgroundColor($r('app.color.qh_form_primary'))
            .borderRadius(15)
            .accessibilityText('快速添加任务')
            .onClick(() => {
              this.openQuickAdd();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.snapshot.weekDays.length === 0) {
          Text('打开应用更新清辉周历')
            .fontSize(13)
            .fontColor($r('app.color.qh_form_muted'))
            .layoutWeight(1)
            .width('100%')
            .textAlign(TextAlign.Center)
        } else {
          Row() {
            ForEach(
              this.snapshot.weekDays.slice(0, 5),
              (day: WeekDay) => {
                this.dayColumn(day)
              },
              (day: WeekDay) => day.isoDate
            )
          }
          .width('100%')
          .layoutWeight(1)
          .alignItems(VerticalAlign.Top)
        }
      }
      .padding(12)
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .borderRadius(16)
    .clip(true)
    .backgroundColor($r('app.color.qh_form_surface'))
  }
}
