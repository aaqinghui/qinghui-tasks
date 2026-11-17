import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { Task, TaskCategory, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhTopBar } from '../components/QhNavigation';
import { QhTaskRow } from '../components/QhTaskRow';
import { QhTextField } from '../components/QhPrimitives';

@ComponentV2
export struct TaskSearchPage {
  @Param dark: boolean = false;
  @Param today: string = '';
  @Event onClose: () => void = () => {};
  @Event onOpenTask: (taskId: string) => void = (taskId: string) => {};
  @Local query: string = '';
  @Local tasks: Task[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const repository = TaskRepository.shared();
    this.tasks = await repository.getAllTasks();
    this.categories = await repository.getCategories();
    this.tags = await repository.getTags();
  }

  private filteredTasks(): Task[] {
    const keyword = this.query.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.tasks;
    }
    return this.tasks.filter((task: Task) =>
      task.title.toLowerCase().includes(keyword) ||
      task.note.toLowerCase().includes(keyword));
  }

  private async toggleTask(task: Task): Promise<void> {
    await TaskRepository.shared().setTaskCompleted(task.id, !task.completed);
    await this.load();
  }

  build() {
    Column() {
      QhTopBar({
        title: '搜索',
        subtitle: `${this.filteredTasks().length} 个结果`,
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Column({ space: QhSpacing.md }) {
        QhTextField({
          value: this.query,
          placeholder: '搜索标题或描述',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.query = value;
          }
        })
        Scroll() {
          Column() {
            if (this.filteredTasks().length === 0) {
              Text('没有找到匹配的任务')
                .width('100%')
                .padding({ top: 80 })
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).muted)
                .textAlign(TextAlign.Center)
            } else {
              ForEach(this.filteredTasks(), (task: Task, index: number) => {
                QhTaskRow({
                  task: task,
                  categories: this.categories,
                  tags: this.tags,
                  today: this.today,
                  dark: this.dark,
                  showDivider: index < this.filteredTasks().length - 1,
                  onToggle: () => {
                    this.toggleTask(task);
                  },
                  onTap: () => {
                    this.onOpenTask(task.id);
                  }
                })
              }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
            }
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .layoutWeight(1)
      .width('100%')
      .padding(QhSpacing.md)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}
