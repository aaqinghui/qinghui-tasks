import { window } from '@kit.ArkUI';
import { qhColors, qhScrimOver } from './QinghuiTheme';

class QhScrimEntry {
  alpha: number = 0;
  top: boolean = true;
  bottom: boolean = false;

  constructor(alpha: number, top: boolean, bottom: boolean) {
    this.alpha = alpha;
    this.top = top;
    this.bottom = bottom;
  }
}

// HarmonyOS paints the system bars outside the app window, so an in-page scrim
// cannot reach them. Every modal host reports its effective scrim alpha here and
// the bars are tinted with the same composite the page would show underneath.
// Bottom sheets leave the navigation bar alone because their surface already
// covers the bottom edge; centered dialogs tint both bars.
class QhSystemBarScrimState {
  private nextId: number = 1;
  private entries: Map<number, QhScrimEntry> = new Map<number, QhScrimEntry>();
  private host: window.Window | undefined = undefined;
  private dark: boolean = false;
  private appliedBar: string = '';
  private applying: boolean = false;
  private dirty: boolean = false;

  attach(host: window.Window, dark: boolean): void {
    this.host = host;
    this.dark = dark;
    this.appliedBar = '';
    this.apply();
  }

  setBase(dark: boolean): void {
    this.dark = dark;
    this.apply();
  }

  register(alpha: number, top: boolean, bottom: boolean): number {
    const id = this.nextId++;
    this.entries.set(id, new QhScrimEntry(this.clamp(alpha), top, bottom));
    this.apply();
    return id;
  }

  update(id: number, alpha: number): void {
    const entry = this.entries.get(id);
    if (entry === undefined) { return; }
    const next = this.clamp(alpha);
    if (Math.abs(entry.alpha - next) < 0.004) { return; }
    entry.alpha = next;
    this.apply();
  }

  release(id: number): void {
    if (this.entries.delete(id)) { this.apply(); }
  }

  barColor(alpha: number, dark: boolean): string {
    const colors = qhColors(dark);
    return alpha > 0 ? qhScrimOver(colors.surface, this.clamp(alpha)) : colors.surface;
  }

  private clamp(value: number): number {
    return Math.max(0, Math.min(1, value));
  }

  private effective(top: boolean): number {
    let alpha = 0;
    this.entries.forEach((entry: QhScrimEntry) => {
      if ((top ? entry.top : entry.bottom) && entry.alpha > alpha) { alpha = entry.alpha; }
    });
    return alpha;
  }

  private apply(): void {
    const host = this.host;
    if (host === undefined) { return; }
    const topAlpha = this.effective(true);
    const bottomAlpha = this.effective(false);
    const colors = qhColors(this.dark);
    const statusBar = this.barColor(topAlpha, this.dark);
    const navigationBar = this.barColor(bottomAlpha, this.dark);
    const key = statusBar + '|' + navigationBar;
    if (key === this.appliedBar) { return; }
    if (this.applying) {
      // setWindowSystemBarProperties is async; ignore events that arrive during
      // a write and re-apply once it settles so the final color reflects the
      // topmost scrim instead of an intermediate modal state.
      this.dirty = true;
      return;
    }
    this.applying = true;
    host.setWindowSystemBarProperties({
      statusBarColor: statusBar,
      statusBarContentColor: colors.ink,
      navigationBarColor: navigationBar,
      navigationBarContentColor: colors.ink,
      enableStatusBarAnimation: false,
      enableNavigationBarAnimation: false
    }).then(() => {
      this.appliedBar = key;
    }).catch(() => {
    }).finally(() => {
      this.applying = false;
      if (this.dirty || this.currentKey() !== this.appliedBar) {
        this.dirty = false;
        this.apply();
      }
    });
  }

  private currentKey(): string {
    const status = this.barColor(this.effective(true), this.dark);
    const navigation = this.barColor(this.effective(false), this.dark);
    return status + '|' + navigation;
  }
}

export const QhSystemBarScrim = new QhSystemBarScrimState();
