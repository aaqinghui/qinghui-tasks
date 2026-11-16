import localUnitTest from './LocalUnit.test';
import repeatProjectionTest from './RepeatProjection.test';

export default function testsuite() {
  localUnitTest();
  repeatProjectionTest();
}
