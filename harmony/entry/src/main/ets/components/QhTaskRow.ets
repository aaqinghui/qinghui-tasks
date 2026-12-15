// One task row: completion checkbox, subtask indent, metadata, optional drag handle and a
// per-row menu. The drag handle claims the vertical pan; TaskListView owns insertion flags
// and hit-testing, this row only renders them. Tap opens the editor, long press opens
// quick actions. Android mirror: design/QhTaskRow.kt.
import { url } from '@kit.ArkTS';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { accessibility } from '@kit.AccessibilityKit';
import { QhMenu } from './QhMenu';
import { common } from '@kit.AbilityKit';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhControl,
  QhMotion,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { Task, TaskCategory, TaskPriority, TaskTag } from '../data/TaskModels';
import { BoardColumn } from '../data/OrganizerModels';
import { canonicalBoardColumn, visibleBoardColumns } from '../data/TaskBoardLogic';
import { taskScheduleLabel } from '../data/TaskLogic';
import { ChecklistItem, decodeChecklistItems } from '../data/TaskJson';
import { QhIcon } from './QhIcon';
import { QhIconButton, QhTaskCheckbox } from './QhPrimitives';
import { taskDragRowId } from './TaskListReorder';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

@ComponentV2
export struct QhTaskRow {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param task: Task = new Task('', '');
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param kanbanColumns: BoardColumn[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param showDivider: boolean = true;
  @Param dense: boolean = false;
  @Param showCategory: boolean = true;
  @Param repeatActionLabel: string = '';
  @Param selectionMode: boolean = false;
  @Param selected: boolean = false;
  @Param depth: number = 0;
  @Param dragEnabled: boolean = false;
  @Param dragging: boolean = false;
  @Param insertBefore: boolean = false;
  @Param insertAfter: boolean = false;
  @Param completionTransition: boolean = false;
  @Param completionPending: boolean = false;
  @Event onReorderStart: (event: GestureEvent) => void = (event: GestureEvent) => {};
  @Event onReorderMove: (event: GestureEvent) => void = (event: GestureEvent) => {};
  @Event onReorderFinish: (event: GestureEvent) => void = (event: GestureEvent) => {};
  @Event onReorderCancel: () => void = () => {};
  @Event onToggle: () => void = () => {};
  @Event onTap: () => void = () => {};
  @Event onQuickActions: () => void = () => {};
  @Event onRepeatAction: () => void = () => {};
  @Local repeatMenuOpen: boolean = false;
  @Local reduceMotion: boolean = false;
  @Local rowPressed: boolean = false;
  private touchX: number = 0;
  private touchY: number = 0;
  private longPressTriggered: boolean = false;

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
  }

  private category(): TaskCategory | undefined {
    return this.categories.find((item: TaskCategory) => item.id === this.task.categoryId);
  }

  private scheduleLabel(): string {
    return taskScheduleLabel(this.task, this.today);
  }

  private isOverdue(): boolean {
    return !this.task.completed &&
      this.task.scheduleDate.length > 0 &&
      this.task.scheduleDate < this.today;
  }

  private priorityColor(): string {
    if (this.task.priority === TaskPriority.high) {
      return qhColors(this.dark).highRed;
    }
    if (this.task.priority === TaskPriority.medium) {
      return qhColors(this.dark).amber;
    }
    if (this.task.priority === TaskPriority.low) {
      return qhRoleColors(this.dark, this.appearancePage, 'row').primary;
    }
    return qhColors(this.dark).muted;
  }

  @Computed
  get checklistText(): string {
    const items = decodeChecklistItems(this.task.checklistJson);
    if (items.length === 0) {
      return '';
    }
    const completed = items.filter((item: ChecklistItem) => item.completed).length;
    return `${completed}/${items.length}`;
  }

  @Computed
  get tagText(): string {
    if (this.task.tagIds.length === 0) {
      return '';
    }
    const tagId = this.task.tagIds[0];
    const first = this.tags.find((tag: TaskTag) => tag.id === tagId);
    const name = first === undefined ? tagId : first.name;
    const more = this.task.tagIds.length - 1;
    return more > 0 ? `#${name} +${more}` : `#${name}`;
  }

  private hasMetadata(): boolean {
    return this.scheduleLabel().length > 0 || this.task.deadlineDate.length > 0 ||
      this.task.priority !== TaskPriority.none ||
      this.task.scheduleTime.length > 0 ||
      this.task.remindersJson.trim().length > 2 ||
      this.task.repeatJson.length > 0 ||
      this.task.repeatInstanceDate.length > 0 ||
      this.checklistText.length > 0 ||
      this.tagText.length > 0 ||
      this.task.url.length > 0 ||
      this.task.pinned;
  }

  @Builder
  metaIcon(name: string, color: string, label: string) {
    QhIcon({
      name: name,
      color: color,
      iconSize: 12
    })
      .margin({ right: 5, bottom: 2 })
      .accessibilityText(label)
  }

  private async openTaskLink(): Promise<void> {
    const raw = this.task.url.trim();
    const link = /^https?:\/\//i.test(raw) ? raw : `https://${raw}`;
    try {
      const parsed = url.URL.parseURL(link);
      if (!parsed.host || !['http:', 'https:'].includes(parsed.protocol)) { throw new Error('Invalid URL'); }
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入有效的网页链接' });
      return;
    }
    try {
      const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await host.openLink(link);
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '没有可打开此链接的应用' });
    }
  }

  private kanbanLabel(): string {
    const status = this.task.kanbanStatus;
    if (status.length === 0) {
      return '';
    }
    const columns = visibleBoardColumns(this.kanbanColumns);
    const column = columns.find((item: BoardColumn) => item.id === status) ??
      columns.find((item: BoardColumn) => canonicalBoardColumn(item.id, this.task.projectId) === status);
    return column?.name ?? status;
  }

  private kanbanColor(): string {
    const status = this.task.kanbanStatus;
    const columns = visibleBoardColumns(this.kanbanColumns);
    const column = columns.find((item: BoardColumn) => item.id === status) ??
      columns.find((item: BoardColumn) => canonicalBoardColumn(item.id, this.task.projectId) === status);
    return column !== undefined && column.color.length > 0
      ? column.color : qhRoleColors(this.dark, this.appearancePage, 'row').primary;
  }

  @Builder
  metaText(label: string, color: string) {
    Text(label)
      .fontSize(QhType.labelMediumSize)
      .lineHeight(QhType.labelMediumLine)
      .fontColor(color)
      .maxLines(1)
      .margin({ right: 5, bottom: 2 })
  }

  @Builder
  dragHandle() {
    Row() {
      QhIcon({ name: 'sort', color: qhColors(this.dark).mutedStrong, iconSize: QhControl.iconMd })
    }
    .width(QhControl.minTouch)
    .height(QhControl.minTouch)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .accessibilityText(`拖动排序：${this.task.title}`)
    .focusable(true)
    .priorityGesture(
      PanGesture({ fingers: 1, direction: PanDirection.Vertical, distance: QhSpacing.xxs })
        .onActionStart((event: GestureEvent) => {
          this.onReorderStart(event);
        })
        .onActionUpdate((event: GestureEvent) => {
          this.onReorderMove(event);
        })
        .onActionEnd((event: GestureEvent) => {
          this.onReorderFinish(event);
        })
        .onActionCancel(() => {
          this.onReorderCancel();
        })
    )
  }

  build() {
    Column() {
      Row() {
        Row() {
          QhTaskCheckbox({
            checked: this.selectionMode ? this.selected : this.task.completed,
            dark: this.dark,
            primary: this.selectionMode,
            busy: this.completionPending,
            animateCompletion: !this.selectionMode,
            accessibilityLabel: this.selectionMode
              ? `${this.selected ? '取消选择' : '选择'}：${this.task.title}`
              : (this.completionPending
                ? QhInteractionRules.completionBusyLabel + '：' + this.task.title
                : (this.task.completed ? `取消完成：${this.task.title}` : `完成：${this.task.title}`)),
            onCheckedChange: (checked: boolean) => {
              this.onToggle();
            }
          })
            .margin({ top: 1 })
          Column({ space: 3 }) {
            Text(this.depth > 0 ? `↳ ${this.task.title}` : this.task.title)
              .width('100%')
              .fontSize(QhType.bodyLargeSize)
              .lineHeight(QhType.bodyLargeLine)
              .fontWeight(QhWeights.medium)
              .fontColor(this.task.completed ? qhColors(this.dark).muted : qhColors(this.dark).ink)
              .maxLines(this.largeFont ? 4 : 2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .decoration({
                type: this.task.completed ? TextDecorationType.LineThrough : TextDecorationType.None,
                color: qhColors(this.dark).muted
              })
            if (this.task.note.length > 0) {
              Text(this.task.note)
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .lineHeight(QhType.bodySmallLine)
                .fontColor(qhColors(this.dark).muted)
                .maxLines(this.largeFont ? 3 : 1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            if (this.hasMetadata()) {
              Flex({ wrap: FlexWrap.Wrap }) {
                if (this.task.pinned) {
                  this.metaIcon('pin', qhRoleColors(this.dark, this.appearancePage, 'row').primary, '已置顶')
                }
                if (this.scheduleLabel().length > 0) {
                  this.metaText(
                    this.scheduleLabel(),
                    this.isOverdue() ? qhColors(this.dark).highRed : qhColors(this.dark).muted
                  )
                }
                if (this.task.deadlineDate.length > 0) {
                  this.metaText(
                    `${!this.task.completed && this.task.deadlineDate < this.today ? '截止已过' : '截止'} ${this.task.deadlineDate}`,
                    !this.task.completed && this.task.deadlineDate < this.today
                      ? qhColors(this.dark).highRed : qhColors(this.dark).mutedStrong
                  )
                }
                if (this.task.priority !== TaskPriority.none) {
                  this.metaText(`◆ ${TaskPriority.label(this.task.priority)}`, this.priorityColor())
                }
                if (this.task.scheduleTime.length > 0 ||
                  this.task.remindersJson.trim().length > 2) {
                  this.metaIcon('time', qhColors(this.dark).muted, '已设置时间')
                }
                if (this.task.repeatJson.length > 0 ||
                  this.task.repeatInstanceDate.length > 0) {
                  this.metaIcon('repeat', qhRoleColors(this.dark, this.appearancePage, 'row').primary, '重复任务')
                }
                if (this.kanbanLabel().length > 0) {
                  this.metaText(this.kanbanLabel(), this.kanbanColor())
                }
                if (this.checklistText.length > 0) {
                  Row({ space: 2 }) {
                    QhIcon({
                      name: 'checklist',
                      color: qhColors(this.dark).muted,
                      iconSize: 12
                    })
                    Text(this.checklistText)
                      .fontSize(QhType.labelMediumSize)
                      .lineHeight(QhType.labelMediumLine)
                      .fontColor(qhColors(this.dark).muted)
                      .maxLines(1)
                  }
                  .margin({ right: 5, bottom: 2 })
                  .accessibilityText(`检查项 ${this.checklistText}`)
                }
                if (this.tagText.length > 0) {
                  this.metaText(this.tagText, qhRoleColors(this.dark, this.appearancePage, 'row').primary)
                }
                if (!this.selectionMode && !this.completionPending && this.task.url.trim().length > 0) {
                  QhIconButton({
                    icon: 'link', iconSize: QhControl.iconSm, dark: this.dark,
                    iconColor: qhRoleColors(this.dark, this.appearancePage, 'row').primary,
                    label: '打开任务链接', onTap: () => { this.openTaskLink(); }
                  })
                }
              }
              .width('100%')
              .margin({ top: 0 })
            }
          }
          .layoutWeight(1)
          .margin({ left: 5 })
          .alignItems(HorizontalAlign.Start)
          if (this.showCategory && this.category() !== undefined) {
            Row({ space: 3 }) {
              Text((this.category() as TaskCategory).icon)
                .fontSize(10)
              Text((this.category() as TaskCategory).name)
                .fontSize(10)
                .lineHeight(12)
                .fontWeight(QhWeights.medium)
                .fontColor((this.category() as TaskCategory).color)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .constraintSize({ maxWidth: 94 })
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .backgroundColor(this.categoryTint())
            .borderRadius(8)
            .margin({ left: QhSpacing.xs, top: 6 })
          }
          if (!this.selectionMode && !this.completionPending && this.repeatActionLabel) {
            QhMenu({ triggerId: `repeat-action-${this.task.id}-${this.task.repeatInstanceDate}`, triggerLabel: '重复任务操作',
              triggerIcon: 'more_vertical', anchored: true, open: this.repeatMenuOpen, dark: this.dark,
              items: [{ id: 'skip', label: '跳过本次', action: () => { this.onRepeatAction(); } }],
              onVisibilityChange: (open: boolean) => { this.repeatMenuOpen = open; } })
          }
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: QhControl.taskRowMinHeight })
        .padding({
          left: this.dense ? 0 : QhSpacing.lg * Math.min(this.depth, 4),
          right: this.dense ? 0 : (this.dragEnabled ? QhSpacing.xxs : QhSpacing.sm),
          top: this.dense ? 0 : qhRole(this.appearancePage, 'row').gap,
          bottom: this.dense ? 0 : qhRole(this.appearancePage, 'row').gap
        })
        .alignItems(VerticalAlign.Top)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.longPressTriggered = false;
            const finger = event.touches[0];
            this.touchX = finger?.x ?? 0;
            this.touchY = finger?.y ?? 0;
            this.rowPressed = !this.completionPending && finger !== undefined;
          } else if (event.type === TouchType.Move && this.rowPressed) {
            const finger = event.touches[0];
            if (finger === undefined || Math.abs(finger.x - this.touchX) > QhSpacing.xs ||
              Math.abs(finger.y - this.touchY) > QhSpacing.xs) {
              this.rowPressed = false;
            }
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.rowPressed = false;
          }
        })
        .gesture(
          LongPressGesture({ repeat: false, duration: QhControlPolicy.longPressMillis })
            .onAction(() => {
              if (this.completionPending) {
                return;
              }
              this.longPressTriggered = true;
              this.rowPressed = false;
              if (!this.selectionMode) {
                this.onQuickActions();
              }
            })
        )
        .onClick(() => {
          if (this.completionPending) {
            return;
          }
          if (this.longPressTriggered) {
            this.longPressTriggered = false;
            return;
          }
          this.onTap();
        })
        .accessibilityText(this.completionPending
          ? QhInteractionRules.completionBusyLabel + '：' + this.task.title
          : (this.selectionMode
            ? `${this.task.title}，${this.selected ? '已选中' : '未选中'}`
            : `${this.task.title}，${this.scheduleLabel()}`))
        if (this.dragEnabled) {
          this.dragHandle()
        }
      }
      .width('100%')
      .backgroundColor(this.completionTransition
        ? qhColors(this.dark).greenSoft
        : (this.selected || this.dragging || this.rowPressed
          ? qhRoleColors(this.dark, this.appearancePage, 'row').primarySoft : qhColors(this.dark).transparent))
      .animation({ duration: this.reduceMotion ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
      if (this.showDivider && qhAppearance(this.appearancePage).layout('divider') === 'inset') {
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
          .margin({ left: 52, right: QhSpacing.sm })
      }
    }
    .width('100%')
    .id(this.dragEnabled ? taskDragRowId(this.task.id) : '')
    .border({
      width: { top: this.dragEnabled ? QhBorder.selected : 0, bottom: this.dragEnabled ? QhBorder.selected : 0 },
      color: {
        top: this.insertBefore ? qhRoleColors(this.dark, this.appearancePage, 'row').primary : qhColors(this.dark).transparent,
        bottom: this.insertAfter ? qhRoleColors(this.dark, this.appearancePage, 'row').primary : qhColors(this.dark).transparent
      }
    })
    .borderRadius(qhRole(this.appearancePage, 'row').radius)
    .transition(this.completionTransition
      ? TransitionEffect.asymmetric(
        TransitionEffect.IDENTITY,
        TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 6 }))
          .animation({ duration: this.reduceMotion ? 0 : QhInteractionRules.emphasizedMillis, curve: Curve.EaseOut })
      )
      : TransitionEffect.IDENTITY)
  }

  private categoryTint(): string {
    const category = this.category();
    if (category === undefined) {
      return qhRoleColors(this.dark, this.appearancePage, 'row').primarySoft;
    }
    const hex = category.color.startsWith('#') ? category.color.substring(1) : category.color;
    return /^[0-9a-fA-F]{6}$/.test(hex) ? `#1C${hex}` : qhRoleColors(this.dark, this.appearancePage, 'row').primarySoft;
  }
}
