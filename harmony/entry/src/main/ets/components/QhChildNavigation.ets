import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

class BackLayer {
  readonly route: string;
  readonly close: () => void;
  constructor(route: string, close: () => void) { this.route = route; this.close = close; }
}

// One instance per Navigation. A transparent child is still mounted beneath the next route.
@ObservedV2
export class ChildNavigation {
  @Trace route: string = '';
  @Trace keyboard: boolean = false;
  private layers: BackLayer[] = [];
  private host: window.Window | undefined = undefined;
  private active: boolean = false;
  private initialBack: boolean = true;
  private appliedBack: boolean = true;
  private updating: boolean = false;
  private onKeyboard = (height: number): void => {
    this.keyboard = height > 0;
    this.refreshBack();
  };

  async attach(context: common.UIAbilityContext): Promise<void> {
    this.active = true;
    try {
      const host = await window.getLastWindow(context);
      if (!this.active) { return; }
      this.initialBack = host.isGestureBackEnabled();
      this.appliedBack = this.initialBack;
      this.host = host;
      host.on('keyboardHeightChange', this.onKeyboard);
      this.refreshBack();
    } catch (_) { /* Explicit page controls and the inner edge work on other window types. */ }
  }

  select(route: string): void {
    this.route = route;
    this.refreshBack();
  }

  private ownsEdges(): boolean {
    return this.active && this.route !== '' && this.route !== 'taskDetail' && this.route !== 'about' && !this.keyboard;
  }

  // Apply changes in order when a pop, keyboard resize and a push happen together.
  private async refreshBack(): Promise<void> {
    if (!this.host || this.updating) { return; }
    const host = this.host;
    this.updating = true;
    try {
      while (this.appliedBack !== (this.initialBack && !this.ownsEdges())) {
        const next = this.initialBack && !this.ownsEdges();
        await host.setGestureBackEnabled(next);
        this.appliedBack = next;
      }
    } catch (_) { /* The system back gesture stays available if the window cannot delegate it. */ }
    finally { this.updating = false; }
  }

  detach(): void {
    this.active = false;
    this.layers = [];
    if (this.host) {
      try { this.host.off('keyboardHeightChange', this.onKeyboard); } catch (_) {}
      this.refreshBack();
    }
  }

  addLayer(close: () => void): void {
    if (this.route && this.route !== 'taskDetail' && this.route !== 'about') {
      this.layers.push(new BackLayer(this.route, close));
    }
  }

  removeLayer(close: () => void): void { this.layers = this.layers.filter((layer: BackLayer) => layer.close !== close); }

  hasLayer(route: string): boolean { return this.frontLayer(route) !== undefined; }

  private frontLayer(route: string): BackLayer | undefined {
    for (let i = this.layers.length - 1; i >= 0; i--) {
      if (this.layers[i].route === route) { return this.layers[i]; }
    }
    return undefined;
  }

  dismissLayer(route: string): boolean {
    const layer = this.frontLayer(route);
    if (!layer) { return false; }
    layer.close();
    return true;
  }
}
