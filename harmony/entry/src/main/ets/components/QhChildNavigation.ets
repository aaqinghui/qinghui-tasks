class BackLayer {
  readonly route: string;
  readonly close: () => void;
  constructor(route: string, close: () => void) { this.route = route; this.close = close; }
}

// Local overlays may consume Back before the native navigation stack.
@ObservedV2
export class ChildNavigation {
  @Trace route: string = '';
  private layers: BackLayer[] = [];

  select(route: string): void { this.route = route; }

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
