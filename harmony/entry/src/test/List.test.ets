import localUnitTest from './LocalUnit.test';
import repeatProjectionTest from './RepeatProjection.test';
import calendarMatrixTest from './CalendarMatrix.test';
import quickAddParserTest from './QuickAddParser.test';
import taskJsonTest from './TaskJson.test';
import taskEditorLogicTest from './TaskEditorLogic.test';

export default function testsuite() {
  localUnitTest();
  repeatProjectionTest();
  calendarMatrixTest();
  quickAddParserTest();
  taskJsonTest();
  taskEditorLogicTest();
}
