import { UIContext } from '@kit.ArkUI';
import { qhColors } from '../theme/QinghuiTheme';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

// Host a notice above either the main tab or a child NavDestination.
export class QhDialogWindow {
  private id: number = -1;
  private scrimId: number = 0;
  async show(ui: UIContext, dark: boolean, content: () => void, onClosed: () => void): Promise<void> {
    if (this.id !== -1) { return; }
    this.id = -2;
    try {
      this.id = await ui.getPromptAction().openCustomDialog({ builder: content, alignment: DialogAlignment.Center,
        width: '86%', autoCancel: true, backgroundColor: Color.Transparent, backgroundBlurStyle: BlurStyle.NONE,
        shadow: { radius: 0, color: Color.Transparent }, maskColor: qhColors(dark).scrim,
        onDidDisappear: () => {
          this.id = -1;
          this.releaseScrim();
          onClosed();
        } });
      this.scrimId = QhSystemBarScrim.register(
        QhInteractionRules.scrimAlpha('systemDialog'),
        QhInteractionRules.scrimTintsStatusBar('systemDialog'),
        QhInteractionRules.scrimTintsNavigationBar('systemDialog'));
    } catch (_) {
      this.id = -1;
      this.releaseScrim();
    }
  }
  close(ui: UIContext): void { if (this.id >= 0) { ui.getPromptAction().closeCustomDialog(this.id); } }

  private releaseScrim(): void {
    if (this.scrimId !== 0) {
      QhSystemBarScrim.release(this.scrimId);
      this.scrimId = 0;
    }
  }
}
