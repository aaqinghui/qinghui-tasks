import { UIContext } from '@kit.ArkUI';
import { qhColors } from '../theme/QinghuiTheme';

// Host a notice above either the main tab or a child NavDestination.
export class QhDialogWindow {
  private id: number = -1;

  /**
   * `mode`: `dialog` (86% centered), `fullScreen` (window page), `bottom` (full-width sheet).
   * All modes draw the same window-level scrim, including above the main bottom tabs.
   */
  async show(
    ui: UIContext,
    dark: boolean,
    content: () => void,
    onClosed: () => void,
    mode: string = 'dialog',
  ): Promise<void> {
    if (this.id !== -1) { return; }
    this.id = -2;
    const onDidDisappear = () => {
      this.id = -1;
      onClosed();
    };
    try {
      if (mode === 'fullScreen') {
        this.id = await ui.getPromptAction().openCustomDialog({
          builder: content,
          alignment: DialogAlignment.Center,
          width: '100%',
          height: '100%',
          cornerRadius: 0,
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhColors(dark).scrim,
          onDidDisappear: onDidDisappear,
        });
      } else if (mode === 'bottom') {
        this.id = await ui.getPromptAction().openCustomDialog({
          builder: content,
          alignment: DialogAlignment.Bottom,
          // The panel owns only its top corners. The window default rounds
          // all four, exposing the mask below the last menu action.
          cornerRadius: 0,
          width: '100%',
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhColors(dark).scrim,
          onDidDisappear: onDidDisappear,
        });
      } else {
        this.id = await ui.getPromptAction().openCustomDialog({
          builder: content,
          alignment: DialogAlignment.Center,
          width: '86%',
          autoCancel: true,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE,
          shadow: { radius: 0, color: Color.Transparent },
          maskColor: qhColors(dark).scrim,
          onDidDisappear: onDidDisappear,
        });
      }
    } catch (_) {
      this.id = -1;
    }
  }

  close(ui: UIContext): void {
    if (this.id >= 0) {
      ui.getPromptAction().closeCustomDialog(this.id);
    }
  }
}
