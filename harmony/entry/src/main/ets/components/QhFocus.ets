import { common } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import { FrameCallback, UIContext } from '@kit.ArkUI';

class QhFocusAfterLayout extends FrameCallback {
  private uiContext: UIContext;
  private id: string;

  constructor(uiContext: UIContext, id: string) {
    super();
    this.uiContext = uiContext;
    this.id = id;
  }

  onIdle(_timeLeftInNano: number): void {
    try {
      const focus = this.uiContext.getFocusController();
      if (focus.isActive()) { focus.requestFocus(this.id); }
    } catch (_) {
      // A newer navigation action can remove the target before this frame.
    }
    const context = this.uiContext.getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined && accessibility.isScreenReaderOpenSync()) {
      accessibility.sendAccessibilityEvent({
        type: 'requestFocusForAccessibility',
        bundleName: context.abilityInfo.bundleName,
        triggerAction: 'common',
        customId: this.id
      }).catch(() => {});
    }
  }
}

export function requestQhFocus(uiContext: UIContext, id: string): void {
  uiContext.postFrameCallback(new QhFocusAfterLayout(uiContext, id));
}
