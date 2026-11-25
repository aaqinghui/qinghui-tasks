import { describe, expect, it } from '@ohos/hypium';
import { addHandPickedTasks } from '../main/ets/data/DayPlanLogic';
import { DayPlanItem, validDayPlan } from '../main/ets/data/OrganizerModels';
import { Task, TaskProject, TaskViewData } from '../main/ets/data/TaskModels';

export default function dayPlanLogicTest() {
  describe('DayPlanLogic', () => {
    it('orders manual selections without duplicating or changing their schedule', 0, () => {
      const dated = new Task('dated', '已排期', '', 'inbox', 'life', '2026-11-26', '09:15');
      const undated = new Task('undated', '待安排');
      const archived = new Task('archived', '归档任务', '', 'old');
      const series = new Task('repeat', '重复实例', '', 'inbox', 'life', '2026-11-25');
      series.repeatJson = '{"enabled":true,"type":"daily","instances":{"2026-11-26":{"date":"2026-11-27"}}}';
      const list = new TaskViewData();
      list.current = [dated];
      const plan: DayPlanItem[] = [
        { taskId: 'undated' }, { taskId: 'dated' }, { taskId: 'archived' },
        { taskId: 'repeat', occurrenceDate: '2026-11-26' }
      ];
      addHandPickedTasks(list, [dated, undated, archived, series],
        [new TaskProject('inbox', '收集箱'), new TaskProject('old', '已归档', true)], plan);
      expect(list.current.map((task: Task) => task.id).join(',')).assertEqual('undated,dated,repeat::2026-11-26');
      expect(list.current[0].scheduleDate).assertEqual('');
      expect(list.current[1].scheduleTime).assertEqual('09:15');
      expect(list.current[2].scheduleDate).assertEqual('2026-11-27');
    });

    it('rejects repeated keys and permits two distinct original dates', 0, () => {
      const left: DayPlanItem = { taskId: 'series', occurrenceDate: '2026-11-25' };
      const right: DayPlanItem = { taskId: 'series', occurrenceDate: '2026-11-26' };
      expect(validDayPlan([left, right])).assertTrue();
      expect(validDayPlan([left, right, left])).assertFalse();
    });
  });
}
