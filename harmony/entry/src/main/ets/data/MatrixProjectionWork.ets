import { taskpool } from '@kit.ArkTS';
import { projectMatrixOccurrences } from './CalendarMatrixLogic';
import { Task } from './TaskModels';

const MATRIX_BATCH_SIZE: number = 16;

@Concurrent
function projectMatrixBatch(serialized: string, today: string): string {
  // Pass text rather than ArkUI-observed objects across threads.
  return JSON.stringify(projectMatrixOccurrences(JSON.parse(serialized) as Task[], today));
}

export async function projectMatrixInBackground(
  tasks: Task[], today: string, isCurrent: () => boolean
): Promise<Task[] | undefined> {
  const byRoot = new Map<string, Task>();
  const recurring: Task[] = [];
  for (const task of tasks) {
    if (task.deleted || task.completed || task.kanbanStatus === 'abandoned') { continue; }
    if (task.repeatJson.length > 0) { recurring.push(task); }
    else { byRoot.set(task.id, task); }
  }
  for (let offset = 0; offset < recurring.length && isCurrent(); offset += MATRIX_BATCH_SIZE) {
    const batch = recurring.slice(offset, offset + MATRIX_BATCH_SIZE);
    let projected: Task[];
    try {
      const result = await taskpool.execute(projectMatrixBatch, JSON.stringify(batch), today);
      if (typeof result !== 'string') { throw new Error('Invalid matrix projection result'); }
      projected = JSON.parse(result) as Task[];
    } catch (_) {
      // Serialization or worker availability must not remove tasks. Yield between
      // individual rows on this fallback path instead of blocking for the whole batch.
      projected = [];
      for (const task of batch) {
        await new Promise<void>((resolve: () => void) => { setTimeout(resolve, 0); });
        if (!isCurrent()) { return undefined; }
        for (const item of projectMatrixOccurrences([task], today)) { projected.push(item); }
      }
    }
    for (const task of projected) {
      byRoot.set(task.repeatSeriesId.length > 0 ? task.repeatSeriesId : task.id, task);
    }
  }
  if (!isCurrent()) { return undefined; }
  const result: Task[] = [];
  for (const task of tasks) {
    const display = byRoot.get(task.id);
    if (display !== undefined) { result.push(display); }
  }
  return result;
}
