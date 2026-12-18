const todayLocalStorage = new LocalStorage();
const TODAY_ABILITY_NAME = 'EntryAbility';

class CardTask {
  taskId: string = '';
  occurrenceDate: string = '';
  title: string = '';
  timeLabel: string = '';
  definitionKey: string = '';
}

class CardSnapshot {
  version: number = 0;
  dateLabel: string = '清辉今日';
  summaryLabel: string = '';
  totalCount: number = 0;
  tasks: CardTask[] = [];
  dataSpaceId: string = '';
  writerGeneration: number = 0;
}

interface TodayAction {
  qh_form_action: string;
  qh_form_source: string;
}

interface TaskAction {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_task_id: string;
  qh_form_occurrence_date: string;
  qh_data_space_id: string;
  qh_writer_generation: number;
}

@Entry(todayLocalStorage)
@Component
struct TodayTasksCard {
  @LocalStorageProp('snapshotJson') @Watch('applySnapshot') snapshotJson: string = '';
  @LocalStorageProp('dimension') dimension: string = '2';
  @State snapshot: CardSnapshot = new CardSnapshot();

  aboutToAppear(): void {
    this.applySnapshot();
  }

  applySnapshot(): void {
    if (this.snapshotJson.length === 0) {
      this.snapshot = new CardSnapshot();
      return;
    }
    try {
      this.snapshot = JSON.parse(this.snapshotJson) as CardSnapshot;
      if (!Array.isArray(this.snapshot.tasks)) this.snapshot.tasks = [];
    } catch (error) {
      this.snapshot = new CardSnapshot();
    }
  }

  private visibleLimit(): number {
    return this.dimension === '2' ? 2 : 8;
  }

  private openToday(): void {
    const params: TodayAction = {
      qh_form_action: 'today',
      qh_form_source: 'today'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: TODAY_ABILITY_NAME,
      params: params
    });
  }

  private openQuickAdd(): void {
    const params: TodayAction = {
      qh_form_action: 'quick_add',
      qh_form_source: 'today'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: TODAY_ABILITY_NAME,
      params: params
    });
  }

  private openTask(item: CardTask): void {
    const params: TaskAction = {
      qh_form_action: 'task',
      qh_form_source: 'today',
      qh_form_task_id: item.taskId,
      qh_form_occurrence_date: item.occurrenceDate,
      qh_data_space_id: this.snapshot.dataSpaceId,
      qh_writer_generation: this.snapshot.writerGeneration
    };
    postCardAction(this, {
      action: 'router',
      abilityName: TODAY_ABILITY_NAME,
      params: params
    });
  }

  @Builder
  taskRow(item: CardTask) {
    Row({ space: 8 }) {
      Text('○')
        .fontSize(18)
        .fontColor($r('app.color.qh_form_primary'))
      Text(item.title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.qh_form_ink'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(item.timeLabel)
        .fontSize(11)
        .fontColor($r('app.color.qh_form_muted'))
        .maxLines(1)
    }
    .width('100%')
    .height(40)
    .onClick(() => {
      this.openTask(item);
    })
    .accessibilityText(`${item.title}，${item.timeLabel}`)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.openToday();
        })
      Column({ space: 2 }) {
        Row({ space: 8 }) {
          Column({ space: 1 }) {
            Text(this.snapshot.dateLabel)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.qh_form_ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.snapshot.summaryLabel)
              .fontSize(11)
              .fontColor($r('app.color.qh_form_muted'))
              .maxLines(1)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .onClick(() => {
            this.openToday();
          })
          Text('+')
            .width(32)
            .height(32)
            .fontSize(21)
            .textAlign(TextAlign.Center)
            .fontColor($r('app.color.qh_form_on_primary'))
            .backgroundColor($r('app.color.qh_form_primary'))
            .borderRadius(16)
            .accessibilityText('快速添加任务')
            .onClick(() => {
              this.openQuickAdd();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.snapshot.tasks.length === 0) {
          Text(this.snapshot.version === 0 ? '打开应用更新今日待办' : '今天没有待办')
            .fontSize(14)
            .fontColor($r('app.color.qh_form_muted'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        } else {
          ForEach(
            this.snapshot.tasks.slice(0, this.visibleLimit()),
            (item: CardTask) => {
              this.taskRow(item)
            },
            (item: CardTask) => `${item.taskId}:${item.occurrenceDate}`
          )
        }
      }
      .padding(12)
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .borderRadius(16)
    .backgroundColor($r('app.color.qh_form_surface'))
  }
}
