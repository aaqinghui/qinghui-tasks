class BackLayer {
  readonly route: string;
  readonly close: () => void;
  constructor(route: string, close: () => void) { this.route = route; this.close = close; }
}

// Local overlays may consume Back before the native navigation stack.
@ObservedV2
export class ChildNavigation {
  @Trace route: string = '';
  @Trace pathDepth: number = 0;
  private layers: BackLayer[] = [];

  showRoute(route: string, pathDepth: number): void {
    this.route = route;
    this.pathDepth = Math.max(0, pathDepth);
  }

  closeCurrent(pathNamesBeforePop: string[]): void {
    this.route = previousChildRoute(pathNamesBeforePop);
    this.pathDepth = Math.max(0, pathNamesBeforePop.length - 1);
  }

  clearRoute(): void {
    this.route = '';
    this.pathDepth = 0;
  }

  drawerAvailable(): boolean {
    return !hasOpenChildPage(this.route, this.pathDepth);
  }

  addLayer(close: () => void): void {
    this.removeLayer(close);
    this.layers.push(new BackLayer(this.route, close));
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

export function previousChildRoute(pathNames: string[]): string {
  return pathNames.length > 1 ? pathNames[pathNames.length - 2] : '';
}

export function hasOpenChildPage(route: string, pathDepth: number): boolean {
  return route.length > 0 || pathDepth > 0;
}
