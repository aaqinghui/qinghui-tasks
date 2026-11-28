import { ExternalSubscriptionForm, ExternalSubscriptionFormErrors } from '../data/ExternalCalendarModels';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhChip, QhTextField } from './QhPrimitives';
import { QhFormHost } from './QhFormHost';

@ComponentV2
export struct ExternalCalendarCreateDialog {
  @Param dark: boolean = false;
  @Param busy: boolean = false;
  @Param errorText: string = '';
  @Param canSave: boolean = false;
  @Param form: ExternalSubscriptionForm = new ExternalSubscriptionForm();
  @Param formErrors: ExternalSubscriptionFormErrors = new ExternalSubscriptionFormErrors();
  @Event onClose: () => void = () => {};
  @Event onFormChange: (form: ExternalSubscriptionForm) => void = () => {};
  @Event onSave: () => void = () => {};

  private update(field: string, value: string): void {
    const current = this.form;
    const next = new ExternalSubscriptionForm(current.kind, current.name, current.url, current.username,
      current.password, current.color, current.enabled);
    switch (field) {
      case 'kind': next.kind = value; break;
      case 'name': next.name = value; break;
      case 'url': next.url = value; break;
      case 'username': next.username = value; break;
      case 'password': next.password = value; break;
    }
    this.onFormChange(next);
  }

  @Builder
  fields() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.xs }) {
        QhChip({ label: 'ICS / WebCal', dark: this.dark, selected: this.form.kind === 'ics', isEnabled: !this.busy,
          onTap: () => { this.update('kind', 'ics'); } })
        QhChip({ label: 'CalDAV', dark: this.dark, selected: this.form.kind === 'caldav', isEnabled: !this.busy,
          onTap: () => { this.update('kind', 'caldav'); } })
      }
      QhTextField({ label: '显示名称', labelInside: true, value: this.form.name, dark: this.dark, isEnabled: !this.busy, maxLength: 120,
        onValueChange: (value: string) => { this.update('name', value); } })
      QhTextField({ label: this.form.kind === 'caldav' ? 'CalDAV 服务器地址' : 'ICS / WebCal 地址', labelInside: true,
        placeholder: this.form.kind === 'caldav' ? 'https://dav.example.com' : 'https://example.com/calendar.ics',
        value: this.form.url,
        dark: this.dark, isEnabled: !this.busy, helper: this.formErrors.url, isError: this.formErrors.url.length > 0,
        onValueChange: (value: string) => { this.update('url', value); } })
      QhTextField({ label: this.form.kind === 'caldav' ? '用户名' : '用户名（可选）', labelInside: true,
        value: this.form.username,
        dark: this.dark, isEnabled: !this.busy, maxLength: 255, onValueChange: (value: string) => { this.update('username', value); } })
      QhTextField({ label: this.form.kind === 'caldav' ? '密码 / 应用专用密码' : '密码（可选）', labelInside: true,
        value: this.form.password,
        inputType: InputType.Password, dark: this.dark, isEnabled: !this.busy, maxLength: 512,
        onValueChange: (value: string) => { this.update('password', value); } })
      if (this.errorText) {
        Text(this.errorText).width('100%').fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).highRed)
      }
      Text('凭据只提交给清辉服务器并加密保存，不会写进任务数据库或日志。')
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    QhFormHost({ presentation: 'dialog', page: 'external', title: '添加外部日历', dark: this.dark, body: () => { this.fields() },
      primaryLabel: this.busy ? '保存中…' : '保存并同步', primaryEnabled: this.canSave && !this.busy,
      secondaryLabel: '取消', onPrimary: this.onSave, onSecondary: this.onClose, onDismiss: this.onClose })
  }
}
