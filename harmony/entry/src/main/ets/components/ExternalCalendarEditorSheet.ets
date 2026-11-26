import { ChildNavigation } from './QhChildNavigation';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhSwitch,
  QhTextField,
  QhTextButton
} from './QhPrimitives';
import { QhIcon } from './QhIcon';
import {
  ExternalSubscriptionForm,
  ExternalSubscriptionFormErrors
} from '../data/ExternalCalendarModels';
import { normalizeExternalColor } from '../data/ExternalCalendarLogic';

@ComponentV2
export struct ExternalCalendarEditorSheet {
  @Consumer('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private closeLayer: () => void = () => { this.onClose(); };
  aboutToDisappear(): void { this.childNavigation.removeLayer(this.closeLayer); }
  aboutToAppear(): void { this.childNavigation.addLayer(this.closeLayer); }

  @Provider('qhAppearancePage') appearancePage: string = 'external';
  @Param dark: boolean = false;
  @Param edit: boolean = false;
  @Param busy: boolean = false;
  @Param errorText: string = '';
  @Param canSave: boolean = false;
  @Param form: ExternalSubscriptionForm = new ExternalSubscriptionForm();
  @Param formErrors: ExternalSubscriptionFormErrors = new ExternalSubscriptionFormErrors();
  @Event onClose: () => void = () => {};
  @Event onFormChange: (form: ExternalSubscriptionForm) => void =
    (form: ExternalSubscriptionForm) => {};
  @Event onSave: () => void = () => {};

  private palette(): string[] {
    const colors = qhColors(this.dark);
    return [colors.primary, colors.green, colors.amber, colors.violet, colors.highRed];
  }

  private replaceForm(
    kind: string,
    name: string,
    url: string,
    username: string,
    password: string,
    color: string,
    enabled: boolean
  ): void {
    this.onFormChange(new ExternalSubscriptionForm(
      kind,
      name,
      url,
      username,
      password,
      color,
      enabled
    ));
  }

  @Builder
  colorChoices() {
    Row({ space: QhSpacing.sm }) {
      ForEach(this.palette(), (color: string) => {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundColor(color)
          if (normalizeExternalColor(this.form.color) === normalizeExternalColor(color)) {
            QhIcon({
              name: 'check',
              color: qhColors(this.dark).onPrimary,
              iconSize: 18
            })
          }
        }
        .width(44)
        .height(44)
        .borderRadius(22)
        .border({
          width: normalizeExternalColor(this.form.color) === normalizeExternalColor(color)
            ? QhBorder.selected
            : QhBorder.hairline,
          color: normalizeExternalColor(this.form.color) === normalizeExternalColor(color)
            ? qhColors(this.dark).ink
            : qhColors(this.dark).line
        })
        .onClick(() => {
          this.replaceForm(
            this.form.kind,
            this.form.name,
            this.form.url,
            this.form.username,
            this.form.password,
            color,
            this.form.enabled
          );
        })
        .accessibilityText(`选择订阅颜色 ${color}`)
      }, (color: string) => color)
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column() {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(qhColors(this.dark).line)
          Blank()
          QhIconButton({
            icon: 'close',
            label: '关闭订阅编辑',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(48)
        .alignItems(VerticalAlign.Center)
        Scroll() {
          Column({ space: QhSpacing.md }) {
            Column({ space: QhSpacing.xxs }) {
              Text(this.edit ? '编辑外部日历' : '新增外部日历')
                .width('100%')
                .fontSize(QhType.headlineSize)
                .fontWeight(QhWeights.bold)
                .fontColor(qhColors(this.dark).ink)
              Text('服务器负责连接日历、加密凭据和展开重复日程；客户端只读取标准化结果。')
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).muted)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            Text('类型')
              .width('100%')
              .fontSize(QhType.labelLargeSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).mutedStrong)
            Row({ space: QhSpacing.xs }) {
              QhChip({
                label: 'ICS / WebCal',
                selected: this.form.kind === 'ics',
                dark: this.dark,
                isEnabled: !this.edit && !this.busy,
                onTap: () => {
                  this.replaceForm(
                    'ics',
                    this.form.name,
                    this.form.url,
                    this.form.username,
                    this.form.password,
                    this.form.color,
                    this.form.enabled
                  );
                }
              })
              QhChip({
                label: 'CalDAV',
                selected: this.form.kind === 'caldav',
                dark: this.dark,
                isEnabled: !this.edit && !this.busy,
                onTap: () => {
                  this.replaceForm(
                    'caldav',
                    this.form.name,
                    this.form.url,
                    this.form.username,
                    this.form.password,
                    this.form.color,
                    this.form.enabled
                  );
                }
              })
            }
            .width('100%')
            QhTextField({
              value: this.form.name,
              label: '名称',
              placeholder: '例如：项目日历',
              helper: this.formErrors.name,
              isError: this.formErrors.name.length > 0,
              dark: this.dark,
              isEnabled: !this.busy,
              maxLength: 120,
              onValueChange: (value: string) => {
                this.replaceForm(
                  this.form.kind,
                  value,
                  this.form.url,
                  this.form.username,
                  this.form.password,
                  this.form.color,
                  this.form.enabled
                );
              }
            })
            QhTextField({
              value: this.form.url,
              label: this.edit ? '新地址（留空保持不变）' : (this.form.kind === 'caldav'
                ? 'CalDAV 地址'
                : 'ICS / WebCal 地址'),
              placeholder: this.form.kind === 'caldav'
                ? 'https://dav.example.com'
                : 'https://example.com/calendar.ics',
              helper: this.formErrors.url.length > 0
                ? this.formErrors.url
                : (this.edit ? '地址不会在本机缓存中保存。' : '支持 http、https 与 webcal。'),
              isError: this.formErrors.url.length > 0,
              dark: this.dark,
              isEnabled: !this.busy,
              inputType: InputType.URL,
              maxLength: 2048,
              onValueChange: (value: string) => {
                this.replaceForm(
                  this.form.kind,
                  this.form.name,
                  value,
                  this.form.username,
                  this.form.password,
                  this.form.color,
                  this.form.enabled
                );
              }
            })
            QhTextField({
              value: this.form.username,
              label: this.edit ? '新用户名（留空保持不变）' : '用户名',
              placeholder: 'CalDAV 账号；公开订阅可留空',
              helper: this.formErrors.username,
              isError: this.formErrors.username.length > 0,
              dark: this.dark,
              isEnabled: !this.busy,
              maxLength: 255,
              onValueChange: (value: string) => {
                this.replaceForm(
                  this.form.kind,
                  this.form.name,
                  this.form.url,
                  value,
                  this.form.password,
                  this.form.color,
                  this.form.enabled
                );
              }
            })
            QhTextField({
              value: this.form.password,
              label: this.edit ? '新密码（留空保持不变）' : '密码 / 应用专用密码',
              placeholder: '凭据只提交到清辉服务器',
              helper: this.formErrors.password.length > 0
                ? this.formErrors.password
                : '密码不会写入普通偏好设置，也不会出现在日志中。',
              isError: this.formErrors.password.length > 0,
              dark: this.dark,
              isEnabled: !this.busy,
              inputType: InputType.Password,
              maxLength: 512,
              onValueChange: (value: string) => {
                this.replaceForm(
                  this.form.kind,
                  this.form.name,
                  this.form.url,
                  this.form.username,
                  value,
                  this.form.color,
                  this.form.enabled
                );
              }
            })
            Text('来源颜色')
              .width('100%')
              .fontSize(QhType.labelLargeSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).mutedStrong)
            this.colorChoices()
            if (this.formErrors.color.length > 0) {
              Text(this.formErrors.color)
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).highRed)
            }
            Row({ space: QhSpacing.sm }) {
              Column({ space: 2 }) {
                Text('启用订阅')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('停用只影响服务器刷新和本机显示，不会删除远端日历。')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhSwitch({
                checked: this.form.enabled,
                dark: this.dark,
                isEnabled: !this.busy,
                onCheckedChange: (checked: boolean) => {
                  this.replaceForm(
                    this.form.kind,
                    this.form.name,
                    this.form.url,
                    this.form.username,
                    this.form.password,
                    this.form.color,
                    checked
                  );
                }
              })
            }
            .width('100%')
            if (this.errorText.length > 0) {
              Text(this.errorText)
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).highRed)
                .padding(QhSpacing.sm)
                .backgroundColor(qhColors(this.dark).redSoft)
                .borderRadius(QhRadius.sm)
            }
            Row().height(QhSpacing.sm)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: '取消',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.onClose();
            }
          })
          Blank()
          QhButton({
            label: this.busy ? '保存中' : '保存订阅',
            tone: 'primary',
            dark: this.dark,
            loading: this.busy,
            isEnabled: !this.busy && this.canSave,
            onTap: () => {
              this.onSave();
            }
          })
        }
        .width('100%')
        .height(64)
      }
      .width('100%')
      .height('92%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        top: QhSpacing.xs,
        bottom: QhSpacing.xs
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
    }
    .width('100%')
    .height('100%')
  }
}
