// Internal Qh component gallery entry, opened from the launcher for manual
// review of shared components and theme variants. It is not a product page and
// reads no task data; the Android mirror is the debug-only QhGalleryActivity.kt.
import { UIAbility } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0x0000;

export default class GalleryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Gallery', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'Qinghui', 'Failed to load Qh Gallery: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'Qinghui', 'Qh Gallery loaded');
    });
  }
}
