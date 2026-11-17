import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { TaskProject, TaskView } from '../data/TaskModels';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct TaskDrawer {
  @Param projects: TaskProject[] = [];
  @Param selectedView: TaskView = TaskView.todayView();
  @Param inboxCount: number = 0;
  @Param todayCount: number = 0;
  @Param upcomingCount: number = 0;
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSelectView: (view: TaskView) => void = (view: TaskView) => {};
  @Event onOpenManagement: () => void = () => {};
  @Event onOpenSettings: () => void = () => {};

  private isSelected(type: string, projectId: string): boolean {
    return this.selectedView.type === type &&
      (type !== TaskView.project || this.selectedView.projectId === projectId);
  }

  @Builder
  navItem(
    icon: string,
    label: string,
    count: number,
    selected: boolean,
    onTap: () => void
  ) {
    Row({ space: QhSpacing.sm }) {
      QhIcon({
        name: icon,
        color: selected ? qhColors(this.dark).primary : qhColors(this.dark).mutedStrong,
        iconSize: 21
      })
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .fontWeight(selected ? QhWeights.semibold : QhWeights.medium)
        .fontColor(selected ? qhColors(this.dark).primary : qhColors(this.dark).ink)
      if (count > 0) {
        Text(`${count}`)
          .fontSize(QhType.labelLargeSize)
          .fontColor(selected ? qhColors(this.dark).primary : qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .height(52)
    .padding({ left: QhSpacing.md, right: QhSpacing.md })
    .borderRadius(QhRadius.md)
    .backgroundColor(selected ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
    .onClick(onTap)
    .accessibilityText(`${label}${count > 0 ? `，${count} 项` : ''}`)
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column() {
        Row({ space: QhSpacing.sm }) {
          Stack({ alignContent: Alignment.Center }) {
            QhIcon({ name: 'completed', color: qhColors(this.dark).primary, iconSize: 20 })
          }
          .width(40)
          .height(40)
          .borderRadius(12)
          .backgroundColor(qhColors(this.dark).primarySoft)
          Column({ space: 1 }) {
            Text('清辉清单')
              .fontSize(QhType.titleLargeSize)
              .fontWeight(QhWeights.bold)
              .fontColor(qhColors(this.dark).ink)
            Text('本地优先 · 可自托管')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          QhIconButton({
            icon: 'close',
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(74)
        .padding({ left: QhSpacing.md, right: QhSpacing.xs })
        .alignItems(VerticalAlign.Center)
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            this.navItem(
              'inbox',
              '收集箱',
              this.inboxCount,
              this.isSelected(TaskView.inbox, 'inbox'),
              (): void => {
                this.onSelectView(TaskView.inboxView());
              }
            )
            this.navItem(
              'today',
              '今天',
              this.todayCount,
              this.isSelected(TaskView.today, ''),
              (): void => {
                this.onSelectView(TaskView.todayView());
              }
            )
            this.navItem(
              'event_note',
              '未来 7 天',
              this.upcomingCount,
              this.isSelected(TaskView.upcoming, ''),
              (): void => {
                this.onSelectView(TaskView.upcomingView());
              }
            )
            Row()
              .width('100%')
              .height(1)
              .backgroundColor(qhColors(this.dark).line)
              .margin({ top: QhSpacing.sm, bottom: QhSpacing.sm })
            Row({ space: QhSpacing.xs }) {
              Text('项目')
                .fontSize(QhType.labelLargeSize)
                .fontWeight(QhWeights.semibold)
                .fontColor(qhColors(this.dark).mutedStrong)
              Blank()
              Text(`${this.projects.filter((project: TaskProject) =>
                project.id !== 'inbox' && !project.archived).length}`)
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).muted)
            }
            .width('100%')
            .padding({ left: QhSpacing.md, right: QhSpacing.md })
            ForEach(
              this.projects.filter((project: TaskProject) =>
                project.id !== 'inbox' && !project.archived),
              (project: TaskProject) => {
                this.navItem(
                  'list',
                  project.name,
                  0,
                  this.isSelected(TaskView.project, project.id),
                  (): void => {
                    this.onSelectView(TaskView.projectView(project.id, project.name));
                  }
                )
              },
              (project: TaskProject) => project.id
            )
            if (this.projects.filter((project: TaskProject) =>
              project.id !== 'inbox' && !project.archived).length === 0) {
              Text('暂无项目')
                .width('100%')
                .padding({ left: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).muted)
            }
            Row()
              .width('100%')
              .height(1)
              .backgroundColor(qhColors(this.dark).line)
              .margin({ top: QhSpacing.sm, bottom: QhSpacing.sm })
            this.navItem('tune', '管理', 0, false, (): void => {
              this.onOpenManagement();
            })
            this.navItem('settings', '设置', 0, false, (): void => {
              this.onOpenSettings();
            })
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Start)
          .padding({ left: QhSpacing.xs, right: QhSpacing.xs, bottom: QhSpacing.xl })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        Column() {
          Text('数据保存在本机，后续可接入清辉服务器。')
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .padding({ left: QhSpacing.md, right: QhSpacing.md, bottom: QhSpacing.md })
        }
      }
      .width('84%')
      .height('100%')
      .padding({ top: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).surface)
      .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 4, offsetY: 0 })
    }
    .width('100%')
    .height('100%')
  }
}
