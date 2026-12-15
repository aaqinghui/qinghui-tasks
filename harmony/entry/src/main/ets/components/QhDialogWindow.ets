import { ImmersiveMode, LevelMode, UIContext } from '@kit.ArkUI';
import { qhScrimColor } from '../theme/QinghuiTheme';
import { QhDialogLifecycle, QhDialogResult } from './QhDialogLifecycle';

export type QhDialogWindowMode = 'dialog' | 'bottom' | 'fullScreen';

@ComponentV2
export struct QhDialogWindowBody {
  @Param mode: string = 'dialog';
  @Require @Param themePage: string;
  @Provider('qhAppearancePage') appearancePage: string = '';
  @BuilderParam content: () => void;

  aboutToAppear(): void { this.updateAppearance(); }

  @Monitor('themePage')
  updateAppearance(): void { this.appearancePage = this.themePage; }

  build() {
    if (this.mode === 'bottom') {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() { this.content() }.width('100%')
      }
      .width('100%')
      .height('100%')
      // The builder spans the immersive window so its panel can reach the
      // physical bottom, but blank space must still fall through to the
      // system dialog mask for autoCancel.
      .hitTestBehavior(HitTestMode.None)
    } else {
      this.content()
    }
  }
}

// Host a notice above either the main tab or a child NavDestination.
export class QhDialogWindow {
  private readonly lifecycle: QhDialogLifecycle = new QhDialogLifecycle();

  isActive(): boolean { return this.lifecycle.isActive(); }

  /**
   * `mode`: `dialog` (86% centered), `fullScreen` (window page), `bottom` (full-width sheet).
   * All modes draw the same window-level scrim, including above the main bottom tabs.
   */
  show(
    ui: UIContext,
    _dark: boolean,
    content: CustomBuilder,
    onClosed: () => void,
    mode: QhDialogWindowMode = 'dialog',
    scrimSurface: string = mode === 'bottom' ? 'bottomSheet' : 'systemDialog',
  ): Promise<QhDialogResult> {
    return this.lifecycle.show((onDidDisappear: () => void): Promise<number> => {
      if (mode === 'fullScreen') {
        return ui.getPromptAction().openCustomDialog({
          builder: content,
          alignment: DialogAlignment.Center,
          width: '100%',
          height: '100%',
          cornerRadius: 0,
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhScrimColor(scrimSurface),
          levelMode: LevelMode.EMBEDDED,
          immersiveMode: ImmersiveMode.EXTEND,
          onDidDisappear: onDidDisappear,
        });
      } else if (mode === 'bottom') {
        return ui.getPromptAction().openCustomDialog({
          // Only a compiled @Builder can mount a ViewV2. A plain callback
          // here would invoke its generated class as a function at runtime.
          builder: content,
          alignment: DialogAlignment.Bottom,
          // The panel owns only its top corners. The window default rounds
          // all four, exposing the mask below the last menu action.
          cornerRadius: 0,
          width: '100%',
          height: '100%',
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhScrimColor(scrimSurface),
          levelMode: LevelMode.EMBEDDED,
          immersiveMode: ImmersiveMode.EXTEND,
          onDidDisappear: onDidDisappear,
        });
      } else {
        return ui.getPromptAction().openCustomDialog({
          builder: content,
          alignment: DialogAlignment.Center,
          width: '86%',
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhScrimColor(scrimSurface),
          levelMode: LevelMode.EMBEDDED,
          immersiveMode: ImmersiveMode.EXTEND,
          onDidDisappear: onDidDisappear,
        });
      }
    }, async (id: number): Promise<void> => {
      await ui.getPromptAction().closeCustomDialog(id);
    }, onClosed);
  }

  close(_ui: UIContext): void { this.lifecycle.close(); }
}
