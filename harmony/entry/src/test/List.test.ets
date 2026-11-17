import localUnitTest from './LocalUnit.test';
import repeatProjectionTest from './RepeatProjection.test';
import calendarMatrixTest from './CalendarMatrix.test';
import quickAddParserTest from './QuickAddParser.test';
import taskJsonTest from './TaskJson.test';
import taskEditorLogicTest from './TaskEditorLogic.test';
import iconCatalogTest from './IconCatalog.test';
import calendarViewLogicTest from './CalendarViewLogic.test';
import behaviorVectorsTest from './BehaviorVectors.test';
import reminderPlanTest from './ReminderPlan.test';
import reminderActionsTest from './ReminderActions.test';
import taskViewLogicTest from './TaskViewLogic.test';
import taskManagementLogicTest from './TaskManagementLogic.test';
import taskFilterLogicTest from './TaskFilterLogic.test';
import authFormLogicTest from './AuthFormLogic.test';
import taskHttpMapperTest from './TaskHttpMapper.test';
import syncConflictLogicTest from './SyncConflictLogic.test';
import syncCursorLogicTest from './SyncCursorLogic.test';

export default function testsuite() {
  localUnitTest();
  repeatProjectionTest();
  calendarMatrixTest();
  quickAddParserTest();
  taskJsonTest();
  taskEditorLogicTest();
  iconCatalogTest();
  calendarViewLogicTest();
  behaviorVectorsTest();
  reminderPlanTest();
  reminderActionsTest();
  taskViewLogicTest();
  taskManagementLogicTest();
  taskFilterLogicTest();
  authFormLogicTest();
  taskHttpMapperTest();
  syncConflictLogicTest();
  syncCursorLogicTest();
}
