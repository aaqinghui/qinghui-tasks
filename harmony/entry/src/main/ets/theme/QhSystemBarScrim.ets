// System icons belong to the window. Backgrounds and masks belong to the
// corresponding ArkUI layers (docs/UI_SCRIM.md). Never chase a transition
// with asynchronous per-frame window color writes.
import { window } from '@kit.ArkUI';
import { qhColors } from './QinghuiTheme';

class QhSystemBarScrimState {
  private pending: Promise<void> = Promise.resolve();

  attach(host: window.Window, dark: boolean): void {
    const colors = qhColors(dark);
    this.pending = this.pending.then(() => {
      // The default window backdrop is system grey. Match the app surface so every
      // status/navigation region not covered by a page layer stays brand-continuous.
      try {
        host.setWindowBackgroundColor(colors.surface);
      } catch (_) {
        console.warn('QH window background color unavailable');
      }
      return host.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: colors.ink,
        navigationBarColor: '#00000000',
        navigationBarContentColor: colors.ink,
        enableStatusBarAnimation: false,
        enableNavigationBarAnimation: false
      });
    }).catch(() => {
      console.warn('QH system bar appearance unavailable');
    });
  }
}

export const QhSystemBarScrim = new QhSystemBarScrimState();
