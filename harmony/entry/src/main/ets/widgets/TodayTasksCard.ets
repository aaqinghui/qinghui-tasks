import {
  decodeTaskFormSnapshot,
  emptyTaskFormSnapshot,
  TASK_FORM_ACTION_QUICK_ADD,
  TASK_FORM_ACTION_TASK,
  TASK_FORM_ACTION_TODAY,
  TASK_FORM_SOURCE_TODAY_TASKS,
  TaskFormItem,
  TaskFormSnapshot
} from '../forms/TaskFormProjection';
import { QhRadius, QhSpacing, QhType } from '../theme/QinghuiTheme';

const ABILITY_NAME: string = 'EntryAbility';

const localStorage = new LocalStorage();

interface CardActionParams {
  qh_form_action: string;
  qh_form_source: string;
}

interface CardTaskActionParams {
  qh_form_action: string;
  qh_form_source: string;
  qh_form_task_id: string;
  qh_form_occurrence_date: string;
}

@Entry(localStorage)
@Component
struct TodayTasksCard {
  @LocalStorageProp('snapshotJson') @Watch('onSnapshotChanged')
  snapshotJson: string = '';
  @LocalStorageProp('dimension') dimension: string = '2*2';
  @State snapshot: TaskFormSnapshot = emptyTaskFormSnapshot();

  aboutToAppear(): void {
    this.applySnapshot();
  }

  onSnapshotChanged(): void {
    this.applySnapshot();
  }

  private applySnapshot(): void {
    this.snapshot = decodeTaskFormSnapshot(this.snapshotJson, this.dimension);
  }

  private openToday(): void {
    const params: CardActionParams = {
      qh_form_action: TASK_FORM_ACTION_TODAY,
      qh_form_source: TASK_FORM_SOURCE_TODAY_TASKS
    };
    postCardAction(this, {
      action: 'router',
      abilityName: ABILITY_NAME,
      params: params
    });
  }

  private openQuickAdd(): void {
    const params: CardActionParams = {
      qh_form_action: TASK_FORM_ACTION_QUICK_ADD,
      qh_form_source: TASK_FORM_SOURCE_TODAY_TASKS
    };
    postCardAction(this, {
      action: 'router',
      abilityName: ABILITY_NAME,
      params: params
    });
  }

  private openTask(item: TaskFormItem): void {
    const params: CardTaskActionParams = {
      qh_form_action: TASK_FORM_ACTION_TASK,
      qh_form_source: TASK_FORM_SOURCE_TODAY_TASKS,
      qh_form_task_id: item.taskId,
      qh_form_occurrence_date: item.occurrenceDate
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
      Row()
        .width(30)
        .height(30)
        .borderRadius(15)
        .backgroundColor($r('app.color.qh_form_primary_soft'))
      Image($r('app.media.qh_icon_add'))
        .width(18)
        .height(18)
        .fillColor($r('app.color.qh_form_primary'))
    }
    .width(48)
    .height(48)
    .accessibilityText('快速添加任务')
    .onClick(() => {
      this.openQuickAdd();
    })
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  @Builder
  taskRow(item: TaskFormItem) {
    Row({ space: QhSpacing.xs }) {
      Row()
        .width(3)
        .height(22)
        .borderRadius(2)
        .backgroundColor(item.overdue
          ? $r('app.color.qh_form_danger')
          : $r('app.color.qh_form_primary'))
      Column({ space: 1 }) {
        Text(item.title)
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.qh_form_ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(item.meta)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(item.overdue
            ? $r('app.color.qh_form_danger')
            : $r('app.color.qh_form_muted_strong'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .onClick(() => {
      this.openTask(item);
    })
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .accessibilityText(`${item.title}，${item.meta}`)
  }

  @Builder
  emptyContent() {
    Column({ space: QhSpacing.xs }) {
      Text(this.snapshot.emptyTitle)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.qh_form_ink'))
        .textAlign(TextAlign.Center)
        .maxLines(2)
      Text(this.snapshot.emptyBody)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor($r('app.color.qh_form_muted'))
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.openToday();
    })
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.openToday();
        })
      Column() {
        Row() {
          Column({ space: 1 }) {
            Text(this.snapshot.title)
              .fontSize(QhType.titleMediumSize)
              .lineHeight(QhType.titleMediumLine)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.qh_form_ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.snapshot.countLabel)
              .fontSize(QhType.labelMediumSize)
              .lineHeight(QhType.labelMediumLine)
              .fontColor($r('app.color.qh_form_muted_strong'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .onClick(() => {
            this.openToday();
          })
          .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
          this.addButton()
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .alignItems(VerticalAlign.Top)

        Divider()
          .strokeWidth(1)
          .color($r('app.color.qh_form_line'))
          .margin({ top: QhSpacing.xxs })

        if (this.snapshot.items.length === 0) {
          this.emptyContent()
        } else {
          List() {
          ForEach(this.snapshot.items, (item: TaskFormItem) => {
              ListItem() {
                this.taskRow(item)
              }
            }, (item: TaskFormItem) => item.key)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .hitTestBehavior(HitTestMode.None)
        }
      }
      .width('100%')
      .height('100%')
      .padding(QhSpacing.sm)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.qh_form_surface'))
    .borderRadius(QhRadius.xl)
    .clip(true)
  }
}
