import { Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  FormExtensionAbility,
  formBindingData,
  formInfo,
  formProvider
} from '@kit.FormKit';

const PREFS_NAME = 'qinghui_native_surfaces';
const SNAPSHOT_KEY = 'widget_snapshot';

function validSnapshot(raw: string): boolean {
  if (raw.length === 0) return false;
  try {
    const parsed = JSON.parse(raw) as Record<string, Object>;
    if (parsed['version'] !== 2) return false;
    const expiresAt = parsed['expiresAt'];
    const offset = parsed['utcOffsetMinutes'];
    if (typeof expiresAt !== 'number' || typeof offset !== 'number') {
      return false;
    }
    if (expiresAt <= Date.now()) return false;
    const currentOffset = -new Date().getTimezoneOffset();
    return currentOffset === offset;
  } catch (error) {
    return false;
  }
}

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    if (typeof formId === 'string' && formId.length > 0) {
      this.refresh(formId);
    }
    return formBindingData.createFormBindingData({ 'snapshotJson': '' });
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    this.refresh(formId);
  }

  onSizeChanged(
    formId: string,
    newDimension: formInfo.FormDimension,
    newRect: formInfo.Rect
  ): void {
    this.refresh(formId);
  }

  onConfigurationUpdate(): void {
    formProvider.getPublishedRunningFormInfos()
      .then((infos: formInfo.RunningFormInfo[]) => {
        for (let index = 0; index < infos.length; index += 1) {
          this.refresh(infos[index].formId);
        }
      })
      .catch(() => {
        // No running card or the form process is unavailable.
      });
  }

  private refresh(formId: string): void {
    preferences.getPreferences(this.context, PREFS_NAME)
      .then(async (store: preferences.Preferences) => {
        const raw = await store.get(SNAPSHOT_KEY, '');
        const snapshot = typeof raw === 'string' && validSnapshot(raw) ? raw : '';
        let dimension = '2';
        try {
          const info = await formProvider.getPublishedRunningFormInfoById(formId);
          dimension = `${info.dimension}`;
        } catch (error) {
          // Keep the compact dimension when Form Kit cannot resolve it.
        }
        await formProvider.updateForm(
          formId,
          formBindingData.createFormBindingData({
            'snapshotJson': snapshot,
            'dimension': dimension
          })
        );
      })
      .catch(() => {
        // Best-effort refresh; the card renders its explicit empty state.
      });
  }
}
