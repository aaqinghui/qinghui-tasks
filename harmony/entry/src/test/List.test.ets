import localUnitTest from './LocalUnit.test';
import repeatProjectionTest from './RepeatProjection.test';
import calendarMatrixTest from './CalendarMatrix.test';

export default function testsuite() {
  localUnitTest();
  repeatProjectionTest();
  calendarMatrixTest();
}
