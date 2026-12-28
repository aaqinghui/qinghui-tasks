// Form Kit lifecycle: keep previews and temporary forms out of the inventory.
// Rendering always reloads the latest per-card privacy policy and active window.
// Only durable, authenticated completion events are sent to the Dart writer.
import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { knownForms, enqueueCheck, refreshForm, removeForm } from '../platform/DesktopHosts';
import { DesktopBackground } from '../platform/DesktopBackground';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const params = want.parameters;
    const id = params?.[formInfo.FormParam.IDENTITY_KEY];
    const name = params?.[formInfo.FormParam.NAME_KEY];
    const dim = params?.[formInfo.FormParam.DIMENSION_KEY];
    const width = params?.[formInfo.FormParam.WIDTH_KEY];
    const height = params?.[formInfo.FormParam.HEIGHT_KEY];
    const location = params?.[formInfo.FormParam.FORM_LOCATION_KEY];
    const temp = params?.[formInfo.FormParam.TEMPORARY_KEY] === true;
    if (typeof id === 'string' && id.length > 0) {
      refreshForm(this.context.filesDir,id,typeof name === 'string'?name:'',
        typeof dim === 'number'?dim:0,temp,true,typeof location==='number'?location:undefined,
          typeof width==='number'?width:0, typeof height==='number'?height:0)
        .then(() => { if (!temp) DesktopBackground.request(this.context); })
        .catch(() => {});
    }
    return formBindingData.createFormBindingData({ 'content': '' });
  }

  onCastToNormalForm(formId: string): void {
    refreshForm(this.context.filesDir,formId,'',0,false,true)
      .then(() => DesktopBackground.request(this.context)).catch(() => {});
  }

  onUpdateForm(formId: string, wantParams?: Record<string,Object>): void {
    refreshForm(this.context.filesDir,formId).finally(() => DesktopBackground.request(this.context)).catch(() => {});
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension, newRect: formInfo.Rect): void {
    refreshForm(this.context.filesDir,formId,'',newDimension,undefined,false,undefined,newRect.width,newRect.height)
      .finally(()=>DesktopBackground.request(this.context)).catch(()=>{});
  }

  onConfigurationUpdate(): void {
    for(const id of knownForms(this.context.filesDir)) this.onUpdateForm(id);
  }

  onRemoveForm(formId: string): void {
    removeForm(this.context.filesDir,formId).catch(() => {});
  }

  onFormEvent(formId: string, message: string): void {
    enqueueCheck(this.context.filesDir,formId,message).then((ok: boolean) => {
      if (ok) DesktopBackground.request(this.context);
    }).catch(() => {});
  }
}
