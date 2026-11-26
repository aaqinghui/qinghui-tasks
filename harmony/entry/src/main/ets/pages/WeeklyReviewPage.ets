import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhDatePickerDialog } from '../components/QhPickers';
import { QhIconButton, QhTextButton } from '../components/QhPrimitives';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { OrganizerKind } from '../data/OrganizerModels';
import { addDaysIso } from '../data/RepeatProjection';
import { TaskBatchAction, TaskBatchTarget, isBatchSeries } from '../data/TaskBatchLogic';
import { todayIso, updatedDateIso } from '../data/TaskLogic';
import { Task } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { ReviewList, ReviewWeek, weeklyReviewGroups } from '../data/WeeklyReviewLogic';

@ComponentV2
export struct WeeklyReviewPage {
  @Provider('qhAppearancePage') appearancePage: string = 'review';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Local week: ReviewWeek = new ReviewWeek(todayIso());
  @Local groups: ReviewList[] = [];
  @Local loading: boolean = true;
  @Local moving: boolean = false;
  @Local chosen: Task | undefined = undefined;
  @Local message: string = '';
  @Local error: string = '';
  @Local limit: number = 40;
  private generation: number = -1;
  private loadId: number = 0;

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    this.load();
  }

  private async load(): Promise<void> {
    const stamp = ++this.loadId;
    const week = this.week;
    const repository = TaskRepository.shared();
    this.loading = true;
    this.error = '';
    try {
      const tasks = await repository.getAllTasks();
      const projects = await repository.getProjects();
      const plans = await repository.organizerEntities(OrganizerKind.dayPlan, week.start, week.end);
      if (stamp === this.loadId && this.generation === repository.accountGeneration) {
        this.groups = weeklyReviewGroups(tasks, projects, plans, week);
      }
    } catch (error) {
      if (stamp === this.loadId) {
        this.error = '暂时无法读取本周数据，请重试。';
      }
    } finally {
      if (stamp === this.loadId) {
        this.loading = false;
      }
    }
  }

  private shift(delta: number): void {
    this.week = new ReviewWeek(addDaysIso(this.week.start, delta * 7));
    this.limit = 40;
    this.message = '';
    this.load();
  }

  private async moveTo(date: string): Promise<void> {
    const task = this.chosen;
    if (task === undefined || this.moving) {
      return;
    }
    this.chosen = undefined;
    this.moving = true;
    this.error = '';
    this.message = '';
    try {
      const change = await TaskRepository.shared().applyTaskBatch([new TaskBatchTarget(task)],
        TaskBatchAction.reschedule, date, this.generation, new Set<string>());
      if (change.changedCount > 0) {
        await this.load();
        this.message = `已安排「${task.title}」到 ${date}`;
      } else {
        this.message = '任务没有改期，可能已安排在这个日期。';
      }
    } catch (error) {
      this.error = '无法安排此任务，请重新选择。';
    } finally {
      this.moving = false;
    }
  }

  private weekLabel(): string {
    const dates = [this.week.start, this.week.end];
    const includeYear = dates[0].slice(0, 4) !== dates[1].slice(0, 4);
    return dates.map((date: string) => (includeYear ? date.slice(0, 4) + '年' : '') +
      Number(date.slice(5, 7)) + '月' + Number(date.slice(8)) + '日').join(' 至 ');
  }

  @Builder
  reviewRows(title: string, tasks: Task[], mode: string) {
    if (tasks.length > 0) {
      Text(`${title} · ${tasks.length}`)
        .width('100%').fontSize(QhType.labelLargeSize).fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).mutedStrong)
      ForEach(tasks.slice(0, this.limit), (task: Task) => {
        Row() {
          Column({ space: QhSpacing.xxs }) {
            Text(task.title)
              .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
            if (mode === 'completed') {
              Text(`完成于 ${updatedDateIso(task.completedAt)}`)
                .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            } else if (task.deadlineDate.length > 0 || task.scheduleDate.length > 0) {
              Text(task.deadlineDate.length > 0 ? `截止 ${task.deadlineDate}` : `安排 ${task.scheduleDate}`)
                .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            if (task.repeatInstanceDate.length > 0) {
              Text(`实例 ${task.repeatInstanceDate}`)
                .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if (mode === 'missed' && !task.completed && !isBatchSeries(task)) {
            QhTextButton({
              label: '改期', dark: this.dark, isEnabled: !this.moving, onTap: () => { this.chosen = task; }
            })
          }
        }
        .width('100%')
        .onClick(() => {
          if (mode === 'missed' && !task.completed && !isBatchSeries(task) && !this.moving) { this.chosen = task; }
        })
      }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
      if (tasks.length > this.limit) {
        QhTextButton({ label: '显示更多任务', dark: this.dark, onTap: () => { this.limit += 40; } })
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        QhTopBar({
          title: '每周回顾', dark: this.dark, showBack: true, showSearch: false, showMore: false,
          onBack: this.onClose
        })
        Row() {
          QhIconButton({ icon: 'chevron_left', label: '上一周', dark: this.dark, onTap: () => { this.shift(-1); } })
          Text(this.weekLabel())
            .layoutWeight(1).textAlign(TextAlign.Center)
            .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
          QhIconButton({ icon: 'chevron_right', label: '下一周', dark: this.dark, onTap: () => { this.shift(1); } })
        }
        .width('100%')
        .backgroundColor(qhColors(this.dark).surface)
        Scroll() {
          Column({ space: qhRole('review', 'card').gap }) {
            if (this.loading) {
              Text('正在读取回顾…').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            if (this.error.length > 0) {
              Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              QhTextButton({ label: '重试', dark: this.dark, onTap: () => { this.load(); } })
            }
            if (this.message.length > 0) {
              Text(this.message).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).primary)
            }
            if (!this.loading && this.groups.length === 0 && this.error.length === 0) {
              Text('这周暂无完成、遗留或下周到期的任务。')
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            ForEach(this.groups, (group: ReviewList) => {
              Column({ space: qhRole('review', 'card').gap }) {
                Text(group.name).width('100%')
                  .fontSize(QhType.titleMediumSize).fontWeight(QhWeights.semibold).fontColor(qhColors(this.dark).ink)
                ForEach(qhOrder('review'), (slot: string) => {
                  if (slot === 'done') { this.reviewRows('本周已完成', group.completed, 'completed') }
                  else { this.reviewRows('本周待跟进', group.missed, 'missed') }
                }, (slot: string) => slot)
                this.reviewRows('下周到期', group.nextDue, 'due')
              }
              .width('100%').padding(QhSpacing.md).backgroundColor(qhColors(this.dark).surface)
              .borderRadius(qhRole('review', 'card').radius).alignItems(HorizontalAlign.Start)
            }, (group: ReviewList) => `${group.id}-${this.loadId}`)
          }
          .width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
        }
        .width('100%').layoutWeight(1)
      }
      .width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
      if (this.chosen !== undefined) {
        Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => { this.chosen = undefined; })
        QhDatePickerDialog({
          dark: this.dark, title: '将遗留任务安排到', initialDate: todayIso(), allowClear: false,
          onSelect: (date: string) => { this.moveTo(date); },
          onDismiss: () => { this.chosen = undefined; }
        })
      }
    }
    .width('100%').height('100%')
  }
}
