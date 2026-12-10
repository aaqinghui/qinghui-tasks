import { QhModalBackdrop } from './QhModalBackdrop';
import { QhProgressMotion } from './QhProgressMotion';
import { common } from '@kit.AbilityKit';
import { FrameCallback, window } from '@kit.ArkUI';
import { dragFraction, editSheetHeight } from '../data/DirectManipulation';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { QhMotion, qhColors } from '../theme/QinghuiTheme';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
import { qhRole } from '../theme/AppearanceTheme';

class DetailRevealFrame extends FrameCallback {
  private update: () => void;

  constructor(update: () => void) { super(); this.update = update; }
  onFrame(_time: number): void { this.update(); }
  onIdle(_remaining: number): void {}
}

@ComponentV2
export struct QhTaskDetailSheet {
  @Param dark: boolean = false;
  @Param ready: boolean = true;
  @Param closing: boolean = false;
  @Param editing: boolean = false;
  @Param expandImmediately: boolean = false;
  @Param documentHeight: number = 0;
  @Param expanded: boolean = false;
  @Param allowExpansion: boolean = true;
  @Param dragEnabled: boolean = true;
  @Param compactDraft: boolean = false;
  @BuilderParam content: () => void;
  @Event onBack: () => void = () => {};
  @Event onClosed: () => void = () => {};
  @Event onScrollable: (canScroll: boolean) => void = (canScroll: boolean) => {};
  @Local revealProgress: number = 0;
  @Local scrimProgress: number = 0;
  @Local available: number = 0;
  @Local systemTop: number = 0;
  @Local systemBottom: number = 0;
  @Local fraction: number = 0;
  @Local keyboardReveal: number = 0;
  private readViewport: number = 0;
  private readTop: number = 0;
  private viewportBottom: number = 0;
  private keyboardTravel: number = 0;
  private mounted: boolean = false;
  private revealQueued: boolean = false;
  private openingRequested: boolean = false;
  private revealMotion: QhProgressMotion = new QhProgressMotion();
  private scrimMotion: QhProgressMotion = new QhProgressMotion();
  private scrimCloseTimer: number = -1;
  private scrimId: number = 0;
  private hostWindow: window.Window | undefined = undefined;
  private systemInsetsChanged = (change: window.AvoidAreaOptions): void => {
    if (change.type === window.AvoidAreaType.TYPE_SYSTEM ||
      change.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
      this.readSystemInsets();
    }
  };
  private willShow = (info: window.KeyboardInfo): void => {
    this.keyboardTravel = Math.max(0, this.viewportBottom - this.getUIContext().px2vp(info.endRect.top));
    if (this.editing && (info.animated === false || this.keyboardTravel === 0)) { this.keyboardReveal = 1; }
  };
  private didShow = (): void => { if (this.editing) { this.keyboardReveal = 1; } };

  async aboutToAppear(): Promise<void> {
    this.mounted = true;
    this.scrimId = QhSystemBarScrim.register(0,
      QhInteractionRules.scrimTintsStatusBar('taskDetail'),
      QhInteractionRules.scrimTintsNavigationBar('taskDetail'));
    try {
      const win = await window.getLastWindow(this.getUIContext().getHostContext() as common.UIAbilityContext);
      if (!this.mounted) { return; }
      this.hostWindow = win;
      win.on('keyboardWillShow', this.willShow);
      win.on('keyboardDidShow', this.didShow);
      this.readSystemInsets();
      win.on('avoidAreaChange', this.systemInsetsChanged);
    } catch (_) { /* Window resizing still drives caret avoidance on other window types. */ }
  }

  aboutToDisappear(): void {
    this.motion.cancel();
    this.revealMotion.cancel();
    this.scrimMotion.cancel();
    if (this.scrimCloseTimer >= 0) {
      clearTimeout(this.scrimCloseTimer);
      this.scrimCloseTimer = -1;
    }
    this.mounted = false;
    QhSystemBarScrim.release(this.scrimId);
    if (this.hostWindow) {
      try { this.hostWindow.off('keyboardWillShow', this.willShow); } catch (_) {}
      try { this.hostWindow.off('keyboardDidShow', this.didShow); } catch (_) {}
      try { this.hostWindow.off('avoidAreaChange', this.systemInsetsChanged); } catch (_) {}
    }
  }

  private readSystemInsets(): void {
    const host = this.hostWindow;
    if (!host) { return; }
    try {
      const system = host.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navigation = host.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const context = this.getUIContext();
      this.systemTop = context.px2vp(system.topRect.height);
      this.systemBottom = context.px2vp(Math.max(system.bottomRect.height, navigation.bottomRect.height));
    } catch (_) {}
  }

  @Monitor('fraction', 'keyboardReveal', 'editing', 'expanded', 'expandImmediately')
  updateScrimBars(): void {
    if (!this.mounted) { return; }
    QhSystemBarScrim.update(this.scrimId, this.detailScrimAlpha());
  }

  // The scrim owns a short fade that is independent of the panel travel. A
  // half-risen sheet already has the full background shade. On close it waits
  // for the panel to travel before fading out.
  private settleScrimOnSchedule(closing: boolean): void {
    if (!closing) {
      if (this.scrimCloseTimer >= 0) {
        clearTimeout(this.scrimCloseTimer);
        this.scrimCloseTimer = -1;
      }
      this.settleScrim(1);
      return;
    }
    if (this.scrimCloseTimer >= 0) { clearTimeout(this.scrimCloseTimer); }
    this.scrimCloseTimer = setTimeout(() => {
      this.scrimCloseTimer = -1;
      if (this.mounted) { this.settleScrim(0); }
    }, 120);
  }

  private settleScrim(target: number): void {
    this.scrimMotion.settle(this.getUIContext(), this.scrimProgress, target, QhInteractionRules.scrimMillis, 'ease-out',
      (value: number) => {
        this.scrimProgress = value;
        QhSystemBarScrim.update(this.scrimId, this.detailScrimAlpha());
      },
      () => {
        this.scrimProgress = target;
        QhSystemBarScrim.update(this.scrimId, this.detailScrimAlpha());
      });
  }

  // Start after the hidden card and mask have a measured layout.
  @Monitor('closing', 'ready')
  scheduleReveal(): void {
    if (!this.mounted || (!this.closing && !this.ready) || this.revealQueued ||
      (!this.closing && (this.openingRequested || this.available <= 0))) { return; }
    this.revealQueued = true;
    this.getUIContext().postFrameCallback(new DetailRevealFrame(() => {
      this.revealQueued = false;
      if (!this.mounted) { return; }
      const closing = this.closing;
      if (closing) {
        this.dragging = false;
        this.motion.cancel();
      } else {
        this.openingRequested = true;
      }
      this.settleScrimOnSchedule(closing);
      this.revealMotion.settle(this.getUIContext(), this.revealProgress, closing ? 0 : 1,
        QhMotion.sheetMs, 'cubic-bezier(0.4,0,0.2,1)',
        (value: number) => { this.revealProgress = value; },
        () => { if (closing && this.mounted && this.closing) { this.onClosed(); } });
    }));
  }

  private resize(area: Area): void {
    this.available = Number(area.height);
    if (!this.closing) { this.scheduleReveal(); }
    if (!this.editing) {
      this.readViewport = this.available;
      this.viewportBottom = Number(area.globalPosition.y) + this.available;
      this.keyboardReveal = 0;
    } else if (this.available < this.readViewport) {
      const covered = this.readViewport - this.available;
      const progress = this.keyboardTravel > 0 ? Math.min(1, covered / this.keyboardTravel) : 1;
      this.keyboardReveal = Math.max(this.keyboardReveal, progress);
    }
  }

  private motion: QhProgressMotion = new QhProgressMotion();
  private startHeight: number = 0;
  private dragging: boolean = false;

  private peekHandleHeight(): number {
    return this.compactDraft ? QhControlPolicy.detailCompactHandle : QhControlPolicy.detailHandle;
  }

  private compactCap(canExpand: boolean): number {
    const windowHeight = this.available + this.systemTop + this.systemBottom;
    const totalCap = QhInteractionRules.taskDetailCompactCap(windowHeight, this.systemTop, canExpand);
    return Math.max(0, totalCap - this.systemBottom);
  }

  private peek(): number {
    return Math.min(this.compactCap(this.allowExpansion), this.peekHandleHeight() + this.documentHeight);
  }

  private heightNow(): number {
    if (this.expandImmediately || this.expanded) { return this.available; }
    if (this.compactDraft) {
      return Math.min(this.compactCap(false), this.peekHandleHeight() + this.documentHeight);
    }
    if (this.editing) { return editSheetHeight(this.available, this.readTop, this.keyboardReveal); }
    return this.peek() + this.fraction * (this.available - this.peek());
  }

  private settle(full: boolean): void {
    this.dragging = false;
    this.motion.settle(this.getUIContext(), this.fraction, full ? 1 : 0, QhMotion.emphasizedMs, 'ease-out',
      (value: number) => { this.fraction = value; }, () => { this.onScrollable(full || this.editing); });
  }

  private start(): void {
    this.dragging = this.allowExpansion && this.dragEnabled && !this.editing &&
      !this.expanded && !this.expandImmediately && !this.closing;
    if (this.dragging) { this.motion.cancel(); }
    this.startHeight = this.heightNow();
  }

  private move(dy: number): void {
    const travel = this.available - this.peek();
    if (this.dragging && travel > 0) {
      this.fraction = dragFraction((this.startHeight - this.peek()) / travel, -dy, travel);
    }
  }

  private expansionProgress(): number {
    if (this.expanded || this.expandImmediately) { return 1; }
    if (this.editing && !this.compactDraft) { return Math.max(this.fraction, this.keyboardReveal); }
    return this.fraction;
  }

  private detailScrimAlpha(): number {
    return QhInteractionRules.taskDetailScrimAlpha(this.scrimProgress, this.expansionProgress());
  }

  private currentHandleHeight(): number {
    return this.peekHandleHeight() * (1 - this.expansionProgress());
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Stack() {
        QhModalBackdrop({ dark: this.dark, fill: Color.Black, onDismiss: this.onBack })
      }.width('100%').height('100%').opacity(this.detailScrimAlpha())
      Column() {
        Row().width(1).height(1).opacity(0).focusable(true).focusOnTouch(false).defaultFocus(true)
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        if (this.currentHandleHeight() > 0) {
          Row() {
            Row().width(36).height(4).borderRadius(2).backgroundColor(qhColors(this.dark).line)
          }.width('100%').height(this.currentHandleHeight()).clip(true).justifyContent(FlexAlign.Center)
          .focusable(this.allowExpansion && this.dragEnabled && !this.expanded && !this.expandImmediately)
          .onClick(() => {
            if (!this.allowExpansion || !this.dragEnabled) { return; }
            if (this.editing) { this.keyboardReveal = 1; }
            else if (!this.expanded && !this.expandImmediately) { this.settle(true); }
          })
          .accessibilityLevel(this.compactDraft || this.expanded || this.expandImmediately ? 'no' : 'auto')
          .accessibilityText(this.editing ? '全屏编辑任务' : '全屏展开任务详情')
        }
        this.content()
      }.id('task-detail-panel').width('100%').height(this.available > 0 ? this.heightNow() : '78%')
      .onAreaChange((_old: Area, area: Area) => {
        if (!this.editing && this.available > 0) { this.readTop = Math.max(0, this.available - Number(area.height)); }
      })
      .translate({ y: (1 - this.revealProgress) * this.heightNow() })
      .opacity(this.ready && this.available > 0 ? 1 : 0)
      .clip(true).backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: this.expanded || (this.editing && !this.compactDraft) ? 0 : qhRole('editor', 'sheet').radius,
        topRight: this.expanded || (this.editing && !this.compactDraft) ? 0 : qhRole('editor', 'sheet').radius })
      .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: QhControlPolicy.detailSlop })
        .onActionStart(() => { this.start(); })
        .onActionUpdate((event: GestureEvent) => { this.move(event.offsetY); })
        .onActionEnd((event: GestureEvent) => {
          if (this.dragging) {
            const travel = this.available - this.peek();
            this.settle(Math.abs(event.velocityY) >= QhControlPolicy.detailFling ? event.velocityY < 0 :
              this.fraction * travel >= Math.min(QhControlPolicy.detailThresholdMin, travel / 2));
          }
        }).onActionCancel(() => { if (this.dragging) { this.settle(false); } }))
    }.width('100%').height('100%').clip(true)
    .onAreaChange((_old: Area, area: Area) => { this.resize(area); })
  }
}
