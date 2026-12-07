import { categoryNeedsUpload } from '../main/ets/data/CategoryMerge';
import { describe, expect, it } from '@ohos/hypium';
import { dragFraction, editSheetHeight, monthPageDelta } from '../main/ets/data/DirectManipulation';
import { resolveTaskHome } from '../main/ets/data/TaskHome';
import { SavedTaskFilter, TaskFilterCriteria, TASK_FILTER_ALL } from '../main/ets/data/TaskFilterLogic';
import { TaskCategory, TaskProject, TaskView } from '../main/ets/data/TaskModels';
import { datePickerCellDate, datePickerMonth, datePickerNextMonday, datePickerSelectedDay, repeatEndAllowed, replacingFirstReminder, scheduleRangeValid } from '../main/ets/data/TaskScheduleDraft';
import { ChildNavigation } from '../main/ets/components/QhChildNavigation';

export default function androidParityTest() {
  describe('AndroidProductionParity', () => {
    it('uploadsOldDeviceCategoriesAndPreservesNewerRemoteChanges', 0, () => {
      const local = new TaskCategory('custom', '旅行', '#336699', 'map', 100);
      expect(categoryNeedsUpload(local, undefined)).assertTrue();
      const newer = new TaskCategory('custom', '旅途', '#336699', 'map', 200);
      local.dirty = true;
      expect(categoryNeedsUpload(local, newer)).assertFalse();
      local.updatedAt = 300;
      local.deletedAt = 300;
      expect(categoryNeedsUpload(local, newer)).assertTrue();
      const seed = new TaskCategory('work', '工作', '#336699', '', 100);
      expect(categoryNeedsUpload(seed, undefined)).assertFalse();
    });
    it('restoresEachIndependentScheduleHome', 0, () => {
      for (const key of [TaskView.inbox, TaskView.today, TaskView.all, TaskView.upcoming]) {
        expect(resolveTaskHome(key, [], [], []).view.type).assertEqual(key);
      }
      const projects = [new TaskProject('p', '工作')];
      expect(resolveTaskHome('project:p', projects, [], []).view.title).assertEqual('工作');
      const category = resolveTaskHome('category:c', projects, [new TaskCategory('c', '生活', '', '')], []);
      expect(category.view.type).assertEqual(TaskView.all);
      expect(category.criteria.projectId).assertEqual(TASK_FILTER_ALL);
      expect(category.criteria.categoryId).assertEqual('c');
      const filter = new SavedTaskFilter('f', '生活', new TaskFilterCriteria('p', 'c'));
      const home = resolveTaskHome('filter:f', projects, [], [filter]);
      expect(home.filterId).assertEqual('f');
      home.criteria.projectId = '';
      expect(filter.criteria.projectId).assertEqual('p');
    });
    it('restoresRootDrawerAvailabilityAfterAChildPageReturns', 0, () => {
      const navigation = new ChildNavigation();
      expect(navigation.drawerAvailable()).assertTrue();

      navigation.showRoute('completed', 1);
      expect(navigation.drawerAvailable()).assertFalse();
      navigation.closeCurrent(['completed']);
      expect(navigation.route).assertEqual('');
      expect(navigation.pathDepth).assertEqual(0);
      expect(navigation.drawerAvailable()).assertTrue();

      navigation.showRoute('settings', 1);
      navigation.showRoute('completed', 2);
      navigation.closeCurrent(['settings', 'completed']);
      expect(navigation.route).assertEqual('settings');
      expect(navigation.pathDepth).assertEqual(1);
      expect(navigation.drawerAvailable()).assertFalse();
      navigation.closeCurrent(['settings']);
      expect(navigation.route).assertEqual('');
      expect(navigation.pathDepth).assertEqual(0);
      expect(navigation.drawerAvailable()).assertTrue();

      navigation.showRoute('management', 1);
      navigation.clearRoute();
      expect(navigation.route).assertEqual('');
      expect(navigation.pathDepth).assertEqual(0);
      expect(navigation.drawerAvailable()).assertTrue();
    });
    it('fallsBackWhenHomeWasRemovedOrIsTransient', 0, () => {
      const projects = [new TaskProject('old', '旧清单', true)];
      const removed = new SavedTaskFilter('old', '旧筛选', new TaskFilterCriteria(), 1, 0, true);
      for (const key of ['project:old', 'filter:old', 'category:old', 'completed', 'trash', 'settings', '']) {
        expect(resolveTaskHome(key, projects, [], [removed]).view.type).assertEqual(TaskView.today);
      }
    });
    it('tracksPartialDragPauseReverseAndBounds', 0, () => {
      expect(dragFraction(0, 75, 300)).assertEqual(0.25);
      expect(dragFraction(0, 30, 300)).assertEqual(0.1);
      expect(dragFraction(1, -90, 300)).assertEqual(0.7);
      expect(dragFraction(1, 12, 300)).assertEqual(1);
      expect(dragFraction(0, -60, 300)).assertEqual(0);
    });
    it('expandsFromTheReadingPositionAsTheKeyboardResizesTheWindow', 0, () => {
      expect(editSheetHeight(760, 300, 0)).assertEqual(460);
      expect(editSheetHeight(640, 300, 0.5)).assertEqual(490);
      expect(editSheetHeight(520, 300, 1)).assertEqual(520);
      expect(editSheetHeight(760, 300, 1)).assertEqual(760);
    });
    it('advancesOnlyOneMonthInEitherDirectionAcrossRingBoundary', 0, () => {
      for (let center = 0; center < 3; center++) {
        expect(monthPageDelta(center, center)).assertEqual(0);
        expect(monthPageDelta((center + 1) % 3, center)).assertEqual(1);
        expect(monthPageDelta((center + 2) % 3, center)).assertEqual(-1);
      }
    });
    it('validatesTimesAcrossMidnightAndRejectsReversedOrImpossibleDates', 0, () => {
      expect(scheduleRangeValid('2026-11-26', '22:30', '2026-11-27', '01:00', false)).assertTrue();
      expect(scheduleRangeValid('2026-11-26', '22:30', '2026-11-26', '01:00', false)).assertFalse();
      expect(scheduleRangeValid('2026-11-26', '', '2026-11-26', '', true)).assertTrue();
      expect(scheduleRangeValid('2026-11-26', '', '2026-11-25', '', true)).assertFalse();
      expect(scheduleRangeValid('2026-11-26', '09:00', '2026-11-26', '09:00', false)).assertFalse();
      expect(scheduleRangeValid('2026-02-30', '', '2026-03-01', '', true)).assertFalse();
      expect(scheduleRangeValid('2026-11-26', '24:30', '2026-11-27', '01:00', false)).assertFalse();
    });
    it('shows a selection only in the draft date month', 0, () => {
      const draft = '2028-01-31';
      const january = datePickerMonth(2028, 1);
      const february = datePickerMonth(2028, 2);
      expect(datePickerSelectedDay(draft, february)).assertEqual(0);
      expect(datePickerSelectedDay(draft, january)).assertEqual(31);
      expect(datePickerCellDate(february, 29)).assertEqual('2028-02-29');
      expect(datePickerNextMonday('2026-11-29')).assertEqual('2026-11-30');
      expect(datePickerNextMonday('2026-11-30')).assertEqual('2026-12-07');
    });
    it('accepts valid repeat endings without weakening invalid bounds', 0, () => {
      expect(repeatEndAllowed('date', '2026-11-26', '2026-11-25', '1')).assertFalse();
      expect(repeatEndAllowed('date', '2026-11-26', '2026-11-26', '1')).assertTrue();
      expect(repeatEndAllowed('count', '2026-11-26', '', '9999')).assertTrue();
      expect(repeatEndAllowed('count', '2026-11-26', '', '0')).assertFalse();
      expect(repeatEndAllowed('count', '2026-11-26', '', '10000')).assertFalse();
    });
    it('preservesOtherRemindersWhenEditingThePrimaryReminder', 0, () => {
      const reminders = ['2026-11-24T08:00', '2026-11-25T08:00', '2026-11-26T08:00'];
      expect(replacingFirstReminder(reminders, reminders[1]).join(',')).assertEqual(reminders.slice(1).join(','));
      expect(replacingFirstReminder(reminders, '').join(',')).assertEqual(reminders.slice(1).join(','));
      expect(replacingFirstReminder(reminders, 'tomorrow').length).assertEqual(3);
      expect(reminders.length).assertEqual(3);
    });
  });
}
