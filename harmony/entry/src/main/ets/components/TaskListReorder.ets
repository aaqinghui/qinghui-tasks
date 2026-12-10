import { Task } from '../data/TaskModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { sameTaskOrderGroup } from '../data/TaskOrderLogic';

export const TASK_LIST_VIEWPORT_ID: string = 'qh-task-list-viewport';

export function taskDragRowId(taskId: string): string {
  return `qh-task-drag-${taskId}`;
}

export class TaskDragRect {
  top: number;
  height: number;

  constructor(top: number, height: number) {
    this.top = top;
    this.height = height;
  }
}

class TaskDragRow {
  id: string;
  top: number;
  bottom: number;

  constructor(id: string, rect: TaskDragRect, offset: number) {
    this.id = id;
    this.top = rect.top + offset;
    this.bottom = this.top + rect.height;
  }
}

@ObservedV2
export class TaskListReorder {
  @Trace sourceId: string = '';
  @Trace targetId: string = '';
  @Trace insertBefore: boolean = true;
  private rows: TaskDragRow[] = [];
  private viewport: TaskDragRect | undefined = undefined;
  private scroller: Scroller | undefined = undefined;
  private measure: ((id: string) => TaskDragRect) | undefined = undefined;
  private onDrop: ((sourceId: string, targetId: string, before: boolean) => void) | undefined = undefined;
  private pointerY: number = 0;
  private scrollTimer: number = -1;

  connect(
    scroller: Scroller,
    measure: (id: string) => TaskDragRect,
    onDrop: (sourceId: string, targetId: string, before: boolean) => void
  ): void {
    this.scroller = scroller;
    this.measure = measure;
    this.onDrop = onDrop;
  }

  start(task: Task, section: Task[], event: GestureEvent): void {
    this.cancel();
    const finger = event.fingerList[0];
    const measure = this.measure;
    if (finger === undefined || measure === undefined) {
      return;
    }
    const viewport = measure(TASK_LIST_VIEWPORT_ID);
    if (viewport.height <= 0) {
      return;
    }
    this.viewport = viewport;
    const offset = this.scroller?.offset()?.yOffset ?? 0;
    // Cache row geometry for the same group once. Scrolling only changes the offset.
    section.forEach((sibling: Task) => {
      if (sibling.id !== task.id && sibling.repeatSeriesId.length === 0 && sameTaskOrderGroup(task, sibling)) {
        const rect = measure(taskDragRowId(sibling.id));
        if (rect.height > 0) {
          this.rows.push(new TaskDragRow(sibling.id, rect, offset));
        }
      }
    });
    if (this.rows.length === 0) {
      return;
    }
    this.rows.sort((left: TaskDragRow, right: TaskDragRow): number => left.top - right.top);
    this.sourceId = task.id;
    this.move(event);
    this.scrollTimer = setInterval(() => {
      this.scrollAtEdge();
    }, 32);
  }

  move(event: GestureEvent): void {
    if (this.sourceId.length > 0) {
      this.pointerY = event.fingerList[0]?.globalY ?? this.pointerY;
      this.updateTarget();
    }
  }

  scrolled(): void {
    if (this.sourceId.length > 0) {
      this.updateTarget();
    }
  }

  finish(event: GestureEvent): void {
    this.move(event);
    const sourceId = this.sourceId;
    const targetId = this.targetId;
    const before = this.insertBefore;
    this.cancel();
    if (sourceId.length > 0 && targetId.length > 0) {
      this.onDrop?.(sourceId, targetId, before);
    }
  }

  cancel(): void {
    if (this.scrollTimer >= 0) {
      clearInterval(this.scrollTimer);
      this.scrollTimer = -1;
    }
    this.rows = [];
    this.viewport = undefined;
    this.sourceId = '';
    this.targetId = '';
  }

  private updateTarget(): void {
    const viewport = this.viewport;
    if (viewport === undefined || this.pointerY < viewport.top || this.pointerY > viewport.top + viewport.height) {
      this.targetId = '';
      return;
    }
    const y = this.pointerY + (this.scroller?.offset()?.yOffset ?? 0);
    let low = 0;
    let high = this.rows.length - 1;
    while (low <= high) {
      const middle = Math.floor((low + high) / 2);
      const row = this.rows[middle];
      if (y < row.top) {
        high = middle - 1;
      } else if (y >= row.bottom) {
        low = middle + 1;
      } else {
        this.insertBefore = y < (row.top + row.bottom) / 2;
        this.targetId = row.id;
        return;
      }
    }
    this.targetId = '';
  }

  private scrollAtEdge(): void {
    const viewport = this.viewport;
    const scroll = this.scroller;
    if (viewport === undefined || scroll === undefined) {
      return;
    }
    const edge = QhControlPolicy.listEdge;
    const speed = QhControlPolicy.listStep;
    if (this.pointerY < viewport.top + edge && (scroll.offset()?.yOffset ?? 0) > 0) {
      scroll.scrollBy(0, -speed);
    } else if (this.pointerY > viewport.top + viewport.height - edge && scroll.isAtEnd() === false) {
      scroll.scrollBy(0, speed);
    }
  }
}
