// FormExtensionAbility behind the today/week cards. The system may create this
// extension without the UIAbility, so handlers rebuild form name and size from
// Form Kit whenever the in-memory map is empty, and card events carry their own
// task/occurrence ids. Widget limits come from design/parity/control-policy.json.
// Android counterparts: TodayTasksWidgetProvider and WeekCalendarWidgetProvider.
import { Configuration, ConfigurationConstant, Want } from '@kit.AbilityKit';
import {
  FormExtensionAbility,
  formBindingData,
  formInfo,
  formProvider
} from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { loadTaskFormSnapshot, loadWeekFormSnapshot } from '../forms/TaskFormData';
import { TaskFormPublisher } from '../forms/TaskFormPublisher';
import { TaskRepository } from '../data/TaskRepository';
import { SyncEngine } from '../data/SyncEngine';
import { CompletionTarget } from '../interaction/QhInteractionRules';
import { ReminderService } from '../reminders/ReminderService';
import {
  loadingTaskFormSnapshot,
  TaskFormLayout,
  TaskFormSnapshot
} from '../forms/TaskFormProjection';
import {
  loadingWeekFormSnapshot,
  WEEK_FORM_DIMENSION_4X4,
  WEEK_FORM_NAME,
  WeekFormSnapshot
} from '../forms/WeekFormProjection';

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

function formNameParameter(parameters: Record<string, Object> | undefined): string {
  if (parameters === undefined) {
    return '';
  }
  const value = parameters[formInfo.FormParam.NAME_KEY];
  return typeof value === 'string' ? value : '';
}

class FormState {
  name: string;
  dimension: string;

  constructor(name: string, dimension: string) {
    this.name = name;
    this.dimension = dimension;
  }
}

interface CardEventMessage {
  action?: string;
  taskId?: string;
  occurrenceDate?: string;
}

export default class EntryFormAbility extends FormExtensionAbility {
  // Form Kit may destroy this extension at any time; the map is only a hot
  // cache, so every handler must fall back to resolveForm() after onStop.
  private forms: Map<string, FormState> = new Map<string, FormState>();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = stringParameter(want.parameters, formInfo.FormParam.IDENTITY_KEY);
    const formName = formNameParameter(want.parameters) === WEEK_FORM_NAME
      ? WEEK_FORM_NAME
      : '';
    const dimension = TaskFormLayout.normalize(
      dimensionParameter(want.parameters)
    );
    if (formId.length > 0) {
      this.forms.set(formId, new FormState(formName, dimension));
      this.refresh(
        formId,
        formName,
        dimension,
        this.context.config.fontSizeScale === undefined
          ? 1
          : this.context.config.fontSizeScale
      );
    }
    // Return a loading binding synchronously: Form Kit expects the first
    // payload from onAddForm, and refresh() replaces it once data is open.
    return formBindingData.createFormBindingData(
      formName === WEEK_FORM_NAME
        ? loadingWeekFormSnapshot().bindingData()
        : loadingTaskFormSnapshot(dimension).bindingData()
    );
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    // Name and dimension arrive independently and may be absent after a process
    // restart. Prefer want params, then cached state, then Form Kit itself.
    const known = dimensionParameter(wantParams);
    const knownName = formNameParameter(wantParams);
    const remembered = this.forms.get(formId);
    if (known.length > 0) {
      if (knownName.length > 0) {
        const name = knownName === WEEK_FORM_NAME ? WEEK_FORM_NAME : '';
        this.forms.set(formId, new FormState(name, known));
        this.refresh(formId, name, known, this.currentFontScale());
        return;
      }
      if (remembered !== undefined) {
        this.forms.set(formId, new FormState(remembered.name, known));
        this.refresh(formId, remembered.name, known, this.currentFontScale());
        return;
      }
      this.resolveForm(formId).then((state: FormState) => {
        const dimension = state.name === WEEK_FORM_NAME
          ? WEEK_FORM_DIMENSION_4X4
          : known;
        this.forms.set(formId, new FormState(state.name, dimension));
        this.refresh(formId, state.name, dimension, this.currentFontScale());
      }).catch(() => {
        this.forms.set(formId, new FormState('', known));
        this.refresh(formId, '', known, this.currentFontScale());
      });
      return;
    }
    if (remembered !== undefined) {
      this.refresh(formId, remembered.name, remembered.dimension, this.currentFontScale());
      return;
    }
    this.resolveForm(formId).then((state: FormState) => {
      this.forms.set(formId, state);
      this.refresh(formId, state.name, state.dimension, this.currentFontScale());
    }).catch(() => {
      this.refresh(
        formId,
        '',
        TaskFormLayout.fromDimensionNumber(2),
        this.currentFontScale()
      );
    });
  }

  onSizeChanged(
    formId: string,
    newDimension: formInfo.FormDimension,
    newRect: formInfo.Rect
  ): void {
    // The week card has a fixed 4x4 layout; only the today card follows the
    // dimension the user resized it to.
    const remembered = this.forms.get(formId);
    if (remembered === undefined) {
      this.resolveForm(formId).then((state: FormState) => {
        const dimension = state.name === WEEK_FORM_NAME
          ? WEEK_FORM_DIMENSION_4X4
          : TaskFormLayout.fromDimensionNumber(newDimension);
        this.forms.set(formId, new FormState(state.name, dimension));
        this.refresh(formId, state.name, dimension, this.currentFontScale());
      }).catch(() => {
        const dimension = TaskFormLayout.fromDimensionNumber(newDimension);
        this.forms.set(formId, new FormState('', dimension));
        this.refresh(formId, '', dimension, this.currentFontScale());
      });
      return;
    }
    const dimension = remembered?.name === WEEK_FORM_NAME
      ? WEEK_FORM_DIMENSION_4X4
      : TaskFormLayout.fromDimensionNumber(newDimension);
    this.forms.set(formId, new FormState(remembered?.name ?? '', dimension));
    this.refresh(formId, remembered?.name ?? '', dimension, this.currentFontScale());
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    // Font scale and color mode are baked into binding text/colors. After a
    // process restart the map is empty, so ask Form Kit which cards are live.
    const fontScale = newConfig.fontSizeScale === undefined ? 1 : newConfig.fontSizeScale;
    if (this.forms.size === 0) {
      formProvider.getPublishedRunningFormInfos().then((infos: formInfo.RunningFormInfo[]) => {
        infos.forEach((info: formInfo.RunningFormInfo) => {
          const name = info.formName === WEEK_FORM_NAME ? WEEK_FORM_NAME : '';
          const dimension = name === WEEK_FORM_NAME
            ? WEEK_FORM_DIMENSION_4X4
            : TaskFormLayout.fromDimensionNumber(info.dimension);
          this.forms.set(info.formId, new FormState(name, dimension));
          this.refresh(info.formId, name, dimension, fontScale);
        });
      }).catch(() => {
        hilog.warn(DOMAIN, TAG, 'Task form configuration refresh found no running forms');
      });
      return;
    }
    this.forms.forEach((state: FormState, formId: string) => {
      this.refresh(formId, state.name, state.dimension, fontScale);
    });
  }

  onFormEvent(formId: string, message: string): void {
    // postCardAction sends a JSON string here. "refresh" is the manual refresh
    // gesture; "complete" carries the occurrence date so only one repeat
    // instance is completed instead of the whole series.
    const text = message.trim();
    if (text.toLowerCase() === 'refresh') {
      this.refreshResolved(formId);
      return;
    }
    const event = this.parseCardEvent(text);
    if (event?.action === 'complete' && event.taskId !== undefined && event.taskId.length > 0) {
      this.completeTask(formId, event.taskId, event.occurrenceDate ?? '').catch((error: Error) => {
        const businessError = error as BusinessError;
        hilog.warn(
          DOMAIN,
          TAG,
          'Task form completion failed: %{public}d',
          typeof businessError.code === 'number' ? businessError.code : 0
        );
      });
    }
  }

  onRemoveForm(formId: string): void {
    this.forms.delete(formId);
  }

  onStop(): void {
    // The extension is being torn down; drop the cache so a later instance
    // cannot read stale name/size state.
    this.forms.clear();
  }

  private async resolveForm(formId: string): Promise<FormState> {
    // Form Kit is the durable source for name/size after process death; the
    // week card is always forced to 4x4 to match its fixed layout.
    const running = await formProvider.getPublishedRunningFormInfoById(formId);
    return new FormState(
      running.formName === WEEK_FORM_NAME ? WEEK_FORM_NAME : '',
      running.formName === WEEK_FORM_NAME
        ? WEEK_FORM_DIMENSION_4X4
        : TaskFormLayout.fromDimensionNumber(running.dimension)
    );
  }

  private parseCardEvent(message: string): CardEventMessage | undefined {
    if (!message.startsWith('{')) {
      return undefined;
    }
    try {
      return JSON.parse(message) as CardEventMessage;
    } catch (_) {
      return undefined;
    }
  }

  private refreshResolved(formId: string): void {
    const state = this.forms.get(formId);
    if (state !== undefined) {
      this.refresh(formId, state.name, state.dimension, this.currentFontScale());
      return;
    }
    this.resolveForm(formId).then((resolved: FormState) => {
      this.forms.set(formId, resolved);
      this.refresh(formId, resolved.name, resolved.dimension, this.currentFontScale());
    }).catch(() => {
      this.refresh(formId, '', TaskFormLayout.fromDimensionNumber(2), this.currentFontScale());
    });
  }

  private async completeTask(formId: string, taskId: string, occurrenceDate: string): Promise<void> {
    const repository = TaskRepository.shared();
    await repository.initialize(this.context);
    // Pin the account generation before the async write. If the workspace
    // switches meanwhile, the repository rejects the stale generation instead
    // of completing a task in the newly signed-in account.
    const generation = repository.accountGeneration;
    await repository.setCompletionForTarget(
      new CompletionTarget(taskId, occurrenceDate),
      true,
      generation
    );
    this.refreshResolved(formId);
    TaskFormPublisher.refreshBackground(
      this.context,
      this.currentFontScale(),
      this.currentDark()
    ).catch(() => {
      hilog.warn(DOMAIN, TAG, 'Task form refresh after completion failed');
    });
    ReminderService.shared().initializeBackground(this.context).then(() => {
      return ReminderService.shared().reconcile(false);
    }).catch(() => {
      hilog.warn(DOMAIN, TAG, 'Task form reminder reconcile failed');
    });
    SyncEngine.shared().initialize(this.context, false).then(() => {
      return SyncEngine.shared().runBackgroundSync();
    }).catch(() => {
      hilog.warn(DOMAIN, TAG, 'Task form background sync failed');
    });
  }

  private currentFontScale(): number {
    return this.context.config.fontSizeScale === undefined
      ? 1
      : this.context.config.fontSizeScale;
  }

  private currentDark(): boolean {
    return this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  private refresh(formId: string, formName: string, dimension: string, fontScale: number,
    dark: boolean = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK): void {
    if (formId.length === 0) {
      return;
    }
    const update = formName === WEEK_FORM_NAME
      ? loadWeekFormSnapshot(this.context, fontScale, dark)
      : loadTaskFormSnapshot(this.context, dimension, fontScale, dark);
    update.then((snapshot: TaskFormSnapshot | WeekFormSnapshot) => {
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
