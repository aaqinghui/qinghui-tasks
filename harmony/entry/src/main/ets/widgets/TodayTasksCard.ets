import { TaskFormAppearance, decodeTaskFormAppearance } from '../forms/TaskFormAppearance';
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
  @LocalStorageProp('appearanceJson') @Watch('onAppearanceChanged')
  appearanceJson: string = '';
  @State appearance: TaskFormAppearance = new TaskFormAppearance();
  @LocalStorageProp('dimension') dimension: string = '2*2';
  @State snapshot: TaskFormSnapshot = emptyTaskFormSnapshot();

  aboutToAppear(): void {
    this.applySnapshot();
    this.onAppearanceChanged();
  }

  onAppearanceChanged(): void {
    this.appearance = decodeTaskFormAppearance(this.appearanceJson);
  }

  private color(value: string, fallback: Resource): ResourceColor {
    return value.length > 0 ? value : fallback;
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
        .borderRadius(this.appearance.actionRadius)
        .backgroundColor(this.color(this.appearance.actionSoft, $r('app.color.qh_form_primary_soft')))
      Image($r('app.media.qh_icon_add'))
        .width(18)
        .height(18)
        .fillColor(this.color(this.appearance.action, $r('app.color.qh_form_primary')))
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
          ? this.color(this.appearance.danger, $r('app.color.qh_form_danger'))
          : this.color(this.appearance.action, $r('app.color.qh_form_primary')))
      Column({ space: 1 }) {
        Text(item.title)
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.color(this.appearance.ink, $r('app.color.qh_form_ink')))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(item.meta)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(item.overdue
            ? this.color(this.appearance.danger, $r('app.color.qh_form_danger'))
            : this.color(this.appearance.mutedStrong, $r('app.color.qh_form_muted_strong')))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .borderRadius(this.appearance.rowRadius)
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
        .fontColor(this.color(this.appearance.ink, $r('app.color.qh_form_ink')))
        .textAlign(TextAlign.Center)
        .maxLines(2)
      Text(this.snapshot.emptyBody)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(this.color(this.appearance.muted, $r('app.color.qh_form_muted')))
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
          if (this.appearance.quickFirst) { this.addButton() }
          Column({ space: 1 }) {
            Text(this.snapshot.title)
              .fontSize(QhType.titleMediumSize)
              .lineHeight(QhType.titleMediumLine)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.color(this.appearance.ink, $r('app.color.qh_form_ink')))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.snapshot.countLabel)
              .fontSize(QhType.labelMediumSize)
              .lineHeight(QhType.labelMediumLine)
              .fontColor(this.color(this.appearance.mutedStrong, $r('app.color.qh_form_muted_strong')))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .onClick(() => {
            this.openToday();
          })
          .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
          if (!this.appearance.quickFirst) { this.addButton() }
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .alignItems(VerticalAlign.Top)

        if (this.appearance.dividers) {
          Divider()
            .strokeWidth(1)
            .color(this.color(this.appearance.line, $r('app.color.qh_form_line')))
            .margin({ top: QhSpacing.xxs })
        }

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
      .padding(this.appearance.gap)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.color(this.appearance.surface, $r('app.color.qh_form_surface')))
    .borderRadius(this.appearance.radius)
    .clip(true)
  }
}
