export class GalleryButtons {
  static readonly primary: string = '保存任务';
  static readonly secondary: string = '稍后提醒';
  static readonly danger: string = '删除任务';
  static readonly text: string = '取消';
  static readonly loading: string = '保存中';
}

export class GalleryChips {
  static readonly filter: string = '全部';
  static readonly category: string = '工作';
  static readonly tag: string = '#本周';
  static readonly priority: string = '高优先级';
}

export class GalleryFields {
  static readonly title: string = '整理本周项目计划';
  static readonly placeholder: string = '准备做什么？';
  static readonly note: string = '把本周要交付的页面和接口列清楚。';
  static readonly error: string = '标题不能为空';
}

export enum GalleryTaskState {
  Normal,
  Selected,
  Overdue,
  Completed
}

export class GalleryTask {
  title: string;
  note: string;
  state: GalleryTaskState;
  schedule: string;
  tag: string;
  priority: string;
  categoryName: string;
  categoryIcon: string;
  categoryTone: string;

  constructor(
    title: string,
    note: string,
    state: GalleryTaskState,
    schedule: string,
    tag: string,
    priority: string,
    categoryName: string,
    categoryIcon: string,
    categoryTone: string
  ) {
    this.title = title;
    this.note = note;
    this.state = state;
    this.schedule = schedule;
    this.tag = tag;
    this.priority = priority;
    this.categoryName = categoryName;
    this.categoryIcon = categoryIcon;
    this.categoryTone = categoryTone;
  }
}

export class GalleryEmpty {
  static readonly title: string = '今天没有安排';
  static readonly body: string = '先记下一件事，稍后再整理。';
}

export class GallerySection {
  static readonly title: string = '已完成';
  static readonly count: number = 3;
}

export class GalleryDialog {
  static readonly title: string = '删除这个任务？';
  static readonly body: string = '删除后仍会在同步记录中保留恢复所需的标记。';
  static readonly confirm: string = '删除';
  static readonly cancel: string = '取消';
}

export class GallerySnackbar {
  static readonly message: string = '任务已完成';
  static readonly action: string = '撤销';
}

export const GALLERY_TASKS: GalleryTask[] = [
  new GalleryTask(
    '整理本周项目计划',
    '把本周要交付的页面和接口列清楚。',
    GalleryTaskState.Normal,
    '今天 18:00',
    '',
    '',
    '工作',
    '🎯',
    'red'
  ),
  new GalleryTask(
    '补充鸿蒙组件验收',
    '等预览确认后再合并。',
    GalleryTaskState.Selected,
    '今天',
    '#本周',
    '',
    '工作',
    '🎯',
    'red'
  ),
  new GalleryTask(
    '提交上季度报销',
    '昨天 · 已逾期',
    GalleryTaskState.Overdue,
    '昨天',
    '',
    '高优先级',
    '工作',
    '🎯',
    'red'
  ),
  new GalleryTask(
    '预约牙科复诊',
    '已完成',
    GalleryTaskState.Completed,
    '',
    '',
    '',
    '生活',
    '☘️',
    'green'
  )
];
