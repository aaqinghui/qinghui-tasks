import { Task } from '../data/TaskModels';
import { FrameCallback, UIContext } from '@kit.ArkUI';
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

class TaskListEdgeFrame extends FrameCallback {
  private readonly callback: (timeNs: number) => void;

  constructor(callback: (timeNs: number) => void) {
    super();
    this.callback = callback;
  }

  onFrame(frameTimeInNano: number): void { this.callback(frameTimeInNano); }
  onIdle(_timeLeftInNano: number): void {}
}

@ObservedV2
export class TaskListReorder {
  @Trace sourceId: string = '';
  @Trace targetId: string = '';
  @Trace insertBefore: boolean = true;
  private rowIds: string[] = [];
  private measuredRows: Map<string, TaskDragRow> = new Map<string, TaskDragRow>();
  private viewport: TaskDragRect | undefined = undefined;
  private ui: UIContext | undefined = undefined;
  private scroller: Scroller | undefined = undefined;
  private measure: ((id: string) => TaskDragRect) | undefined = undefined;
  private onDrop: ((sourceId: string, targetId: string, before: boolean) => void) | undefined = undefined;
  private pointerY: number = 0;
  private edgeFrameQueued: boolean = false;
  private dragGeneration: number = 0;
  private lastEdgeFrameNs: number = 0;

  connect(
    scroller: Scroller,
    ui: UIContext,
    measure: (id: string) => TaskDragRect,
    onDrop: (sourceId: string, targetId: string, before: boolean) => void
  ): void {
    this.scroller = scroller;
    this.ui = ui;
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
    // The rendered section already has visual order. Measure only binary-search candidates,
    // lazily caching their coordinates in content space instead of probing every native row.
    this.rowIds = section.filter((sibling: Task) =>
      sibling.id !== task.id && sibling.repeatSeriesId.length === 0 && sameTaskOrderGroup(task, sibling))
      .map((sibling: Task) => sibling.id);
    if (this.rowIds.length === 0) {
      return;
    }
    this.sourceId = task.id;
    this.move(event);
  }

  move(event: GestureEvent): void {
    if (this.sourceId.length > 0) {
      this.pointerY = event.fingerList[0]?.globalY ?? this.pointerY;
      this.updateTarget();
      this.queueEdgeFrame();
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
    this.dragGeneration += 1;
    this.edgeFrameQueued = false;
    this.lastEdgeFrameNs = 0;
    this.rowIds = [];
    this.measuredRows.clear();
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
    const offset = this.scroller?.offset()?.yOffset ?? 0;
    const y = this.pointerY + offset;
    let low = 0;
    let high = this.rowIds.length - 1;
    while (low <= high) {
      const middle = Math.floor((low + high) / 2);
      const id = this.rowIds[middle];
      let row = this.measuredRows.get(id);
      if (row === undefined) {
        const rect = this.measure?.(taskDragRowId(id));
        if (rect === undefined || rect.height <= 0) {
          // Do not infer a drop target if its row disappeared during the drag.
          this.targetId = '';
          return;
        }
        row = new TaskDragRow(id, rect, offset);
        this.measuredRows.set(id, row);
      }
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

  private edgeDirection(): number {
    const viewport = this.viewport;
    const scroll = this.scroller;
    if (viewport === undefined || scroll === undefined) {
      return 0;
    }
    const edge = QhControlPolicy.listEdge;
    if (this.pointerY < viewport.top + edge && (scroll.offset()?.yOffset ?? 0) > 0) {
      return -1;
    }
    if (this.pointerY > viewport.top + viewport.height - edge && scroll.isAtEnd() === false) {
      return 1;
    }
    return 0;
  }

  private queueEdgeFrame(): void {
    const ui = this.ui;
    if (this.edgeFrameQueued || ui === undefined || this.sourceId.length === 0) { return; }
    if (this.edgeDirection() === 0) {
      this.lastEdgeFrameNs = 0;
      return;
    }
    const generation = this.dragGeneration;
    this.edgeFrameQueued = true;
    ui.postFrameCallback(new TaskListEdgeFrame((timeNs: number) => {
      if (generation !== this.dragGeneration) { return; }
      this.edgeFrameQueued = false;
      const direction = this.edgeDirection();
      if (direction === 0) { this.lastEdgeFrameNs = 0; return; }
      // Retain the old scroll speed, but divide travel over display frames instead of 32 ms jumps.
      const elapsedMs = this.lastEdgeFrameNs === 0 ? 16 :
        Math.min(32, Math.max(0, (timeNs - this.lastEdgeFrameNs) / 1000000));
      this.lastEdgeFrameNs = timeNs;
      this.scroller?.scrollBy(0, direction * QhControlPolicy.listStep * elapsedMs / 32);
      this.queueEdgeFrame();
    }));
  }
}
