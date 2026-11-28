import { Configuration, ConfigurationConstant, Want } from '@kit.AbilityKit';
import {
  FormExtensionAbility,
  formBindingData,
  formInfo,
  formProvider
} from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { loadTaskFormSnapshot } from '../forms/TaskFormData';
import {
  loadingTaskFormSnapshot,
  TaskFormLayout,
  TaskFormSnapshot
} from '../forms/TaskFormProjection';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiTaskForm';

function stringParameter(
  parameters: Record<string, Object> | undefined,
  key: string
): string {
  if (parameters === undefined) {
    return '';
  }
  const value = parameters[key];
  return typeof value === 'string' ? value : '';
}

function dimensionParameter(parameters: Record<string, Object> | undefined): string {
  if (parameters === undefined) {
    return '';
  }
  const value = parameters[formInfo.FormParam.DIMENSION_KEY];
  return typeof value === 'number'
    ? TaskFormLayout.fromDimensionNumber(value)
    : '';
}

export default class EntryFormAbility extends FormExtensionAbility {
  private dimensions: Map<string, string> = new Map<string, string>();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = stringParameter(want.parameters, formInfo.FormParam.IDENTITY_KEY);
    const dimension = TaskFormLayout.normalize(
      dimensionParameter(want.parameters)
    );
    if (formId.length > 0) {
      this.dimensions.set(formId, dimension);
      this.refresh(
        formId,
        dimension,
        this.context.config.fontSizeScale === undefined
          ? 1
          : this.context.config.fontSizeScale
      );
    }
    return formBindingData.createFormBindingData(
      loadingTaskFormSnapshot(dimension).bindingData()
    );
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    const known = dimensionParameter(wantParams);
    const remembered = this.dimensions.get(formId);
    if (known.length > 0) {
      this.dimensions.set(formId, known);
      this.refresh(formId, known, this.currentFontScale());
      return;
    }
    if (remembered !== undefined) {
      this.refresh(formId, remembered, this.currentFontScale());
      return;
    }
    this.resolveDimension(formId).then((dimension: string) => {
      this.dimensions.set(formId, dimension);
      this.refresh(formId, dimension, this.currentFontScale());
    }).catch(() => {
      this.refresh(formId, TaskFormLayout.fromDimensionNumber(2), this.currentFontScale());
    });
  }

  onSizeChanged(
    formId: string,
    newDimension: formInfo.FormDimension,
    newRect: formInfo.Rect
  ): void {
    const dimension = TaskFormLayout.fromDimensionNumber(newDimension);
    this.dimensions.set(formId, dimension);
    this.refresh(formId, dimension, this.currentFontScale());
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.dimensions.forEach((dimension: string, formId: string) => {
      this.refresh(
        formId,
        dimension,
        newConfig.fontSizeScale === undefined ? 1 : newConfig.fontSizeScale
      );
    });
  }

  onFormEvent(formId: string, message: string): void {
    if (message.trim().toLowerCase() !== 'refresh') {
      return;
    }
    const dimension = this.dimensions.get(formId);
    this.refresh(formId, dimension === undefined
      ? TaskFormLayout.fromDimensionNumber(2)
      : dimension, this.currentFontScale());
  }

  onRemoveForm(formId: string): void {
    this.dimensions.delete(formId);
  }

  onStop(): void {
    this.dimensions.clear();
  }

  private async resolveDimension(formId: string): Promise<string> {
    const running = await formProvider.getPublishedRunningFormInfoById(formId);
    return TaskFormLayout.fromDimensionNumber(running.dimension);
  }

  private currentFontScale(): number {
    return this.context.config.fontSizeScale === undefined
      ? 1
      : this.context.config.fontSizeScale;
  }

  private refresh(formId: string, dimension: string, fontScale: number,
    dark: boolean = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK): void {
    if (formId.length === 0) {
      return;
    }
    loadTaskFormSnapshot(this.context, dimension, fontScale, dark).then((snapshot: TaskFormSnapshot) => {
      return formProvider.updateForm(
        formId,
        formBindingData.createFormBindingData(snapshot.bindingData())
      );
    }).catch((error: Error) => {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        TAG,
        'Task form refresh failed: %{public}d',
        typeof businessError.code === 'number' ? businessError.code : 0
      );
    });
  }
}
