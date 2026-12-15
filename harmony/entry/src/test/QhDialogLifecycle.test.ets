import { describe, expect, it } from '@ohos/hypium';
import { QhDialogLifecycle, QhDialogResult } from '../main/ets/components/QhDialogLifecycle';

export default function qhDialogLifecycleTest(): void {
  describe('QhDialogLifecycle', () => {
    it('closes a late native window and keeps ownership until it disappears', 0, async () => {
      const lifecycle = new QhDialogLifecycle();
      let mount: (id: number) => void = (_id: number): void => {};
      let disappear: () => void = (): void => {};
      let onClosedCount = 0;
      const mounted = new Promise<number>((resolve: (id: number) => void) => { mount = resolve; });
      const closes: number[] = [];
      const open = (onDidDisappear: () => void): Promise<number> => {
        disappear = onDidDisappear;
        return mounted;
      };
      const close = async (id: number): Promise<void> => { closes.push(id); };
      const first = lifecycle.show(open, close, () => { onClosedCount += 1; });
      lifecycle.close();
      expect(await lifecycle.show(open, close, () => {})).assertEqual(QhDialogResult.Busy);
      expect(closes.length).assertEqual(0);

      mount(41);
      expect(await first).assertEqual(QhDialogResult.Cancelled);
      lifecycle.close();
      expect(closes.join(',')).assertEqual('41');
      expect(lifecycle.isActive()).assertTrue();
      disappear();
      disappear();
      expect(onClosedCount).assertEqual(1);
      expect(lifecycle.isActive()).assertFalse();
    });

    it('allows retry after native open fails without inventing a dismissal', 0, async () => {
      const lifecycle = new QhDialogLifecycle();
      const close = async (_id: number): Promise<void> => {};
      let onClosedCount = 0;
      const onClosed = (): void => { onClosedCount += 1; };
      const fail = async (_onDidDisappear: () => void): Promise<number> => { throw new Error('unavailable'); };
      const succeed = async (_onDidDisappear: () => void): Promise<number> => 42;
      expect(await lifecycle.show(fail, close, onClosed)).assertEqual(QhDialogResult.Failed);
      expect(lifecycle.isActive()).assertFalse();
      expect(onClosedCount).assertEqual(0);
      expect(await lifecycle.show(succeed, close, onClosed)).assertEqual(QhDialogResult.Opened);
      expect(lifecycle.isActive()).assertTrue();
    });
  });
}
