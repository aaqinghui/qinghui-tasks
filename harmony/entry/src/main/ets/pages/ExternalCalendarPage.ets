// Management for external calendar subscriptions. Subscriptions and encrypted
// credentials are server-owned; this page edits metadata and reads standardized events
// through the client/cache, never writing external events into task tables or stats.
// Android mirror: ExternalCalendarScreen.kt + ExternalCalendarController.kt.
// API contract: docs/API.md (external calendar endpoints).
import { qhOrder, qhRole } from '../theme/AppearanceTheme';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import {
  QhFloatingActionButton, QhIconButton,
  QhTextButton
} from '../components/QhPrimitives';
import { QhContentDialog } from '../components/QhContentDialog';
import { QhEmptyState } from '../components/QhBusiness';
import { QhIcon } from '../components/QhIcon';
import {
  ExternalCalendarSessionState,
  ExternalCalendarSubscription,
  ExternalSubscriptionForm,
  ExternalSubscriptionFormErrors,
  ExternalSubscriptionWriteJson
} from '../data/ExternalCalendarModels';
import {
  ExternalCalendarHttpClient,
  ExternalCalendarSession,
  externalHttpErrorKind,
  externalHttpErrorUserMessage
} from '../data/ExternalCalendarHttp';
import { ExternalCalendarCache } from '../data/ExternalCalendarCache';
import {
  ExternalErrorKind, ExternalSubscriptionStatus, externalSubscriptionStatus,
  normalizeExternalColor,
  removeExternalSubscription,
  upsertExternalSubscription,
  validateExternalSubscriptionForm
} from '../data/ExternalCalendarLogic';
import { publishExternalCalendarChanged } from '../data/ExternalCalendarChangeBus';
import { SyncEngine } from '../data/SyncEngine';
import { ExternalCalendarCreateDialog } from '../components/ExternalCalendarCreateDialog';
import { ExternalCalendarSubscriptionCard } from '../components/ExternalCalendarSubscriptionCard';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QH_EXTERNAL_CALENDAR_COLORS } from '../data/ColorPalettes';

const DOMAIN: number = 0x0000;

@ComponentV2
export struct ExternalCalendarPage {
  @Provider('qhAppearancePage') appearancePage: string = 'external';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Local subscriptions: ExternalCalendarSubscription[] = [];
  @Local session: ExternalCalendarSessionState = new ExternalCalendarSessionState();
  @Local loading: boolean = true;
  @Local remoteLoading: boolean = false;
  @Local statusMessage: string = '';
  @Local statusTone: string = 'muted';
  @Local busySubscriptionId: string = '';
  @Local editorOpen: boolean = false;
  @Local editorBusy: boolean = false;
  @Local editorError: string = '';
  @Local form: ExternalSubscriptionForm = new ExternalSubscriptionForm();
  @Local formErrors: ExternalSubscriptionFormErrors = new ExternalSubscriptionFormErrors();
  @Local infoOpen: boolean = false;
  @Local confirmOpen: boolean = false;
  @Local confirmTargetId: string = '';
  @Local confirmTargetName: string = '';
  @Local colorEditTarget: ExternalCalendarSubscription | undefined = undefined;

  aboutToAppear(): void {
    this.initialize();
  }

  private async initialize(): Promise<void> {
    this.loading = true;
    this.statusMessage = '';
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        throw new Error('UIAbilityContext is unavailable');
      }
      await SyncEngine.shared().initialize(hostContext as common.UIAbilityContext);
      this.session = await ExternalCalendarSession.load();
      if (!this.session.authenticated) {
        this.subscriptions = [];
        this.statusMessage = this.session.error.length > 0
          ? this.session.error
          : '请先登录清辉服务器。';
        this.statusTone = 'danger';
        return;
      }
      try {
        this.subscriptions = await ExternalCalendarCache.shared().getSubscriptions(
          this.session.workspaceId
        );
        if (this.subscriptions.length > 0) {
          this.statusMessage = '已显示本机缓存，正在核对服务器订阅…';
          this.statusTone = 'primary';
        }
      } catch (error) {
        this.subscriptions = [];
      }
      await this.fetchSubscriptions(false);
    } catch (error) {
      this.statusMessage = '外部日历初始化失败，请返回后重试。';
      this.statusTone = 'danger';
    } finally {
      this.loading = false;
    }
  }

  private client(session: ExternalCalendarSessionState): ExternalCalendarHttpClient {
    return new ExternalCalendarHttpClient(session.serverUrl, session.deviceId);
  }

  private async fetchSubscriptions(showSuccess: boolean): Promise<void> {
    if (!this.session.authenticated || this.remoteLoading) {
      return;
    }
    this.remoteLoading = true;
    const session = this.session;
    try {
      const rows = await this.client(session).listSubscriptions(session.token);
      await ExternalCalendarCache.shared().saveSubscriptions(session.workspaceId, rows);
      this.subscriptions = rows;
      hilog.info(DOMAIN, 'QinghuiExternal',
        'subscriptions refresh ok count=%{public}d', rows.length);
      this.statusMessage = showSuccess ? `已同步 ${rows.length} 个订阅。` : '';
      this.statusTone = 'success';
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized(session);
        return;
      }
      hilog.warn(DOMAIN, 'QinghuiExternal',
        'subscriptions refresh failed kind=%{public}s', externalHttpErrorKind(error));
      this.statusMessage = externalHttpErrorUserMessage(error, '读取订阅') +
        (this.subscriptions.length > 0 ? ' 已继续显示本机缓存。' : '');
      this.statusTone = 'warning';
    } finally {
      this.remoteLoading = false;
    }
  }

  private async handleUnauthorized(session: ExternalCalendarSessionState): Promise<void> {
    if (!await SyncEngine.shared().invalidateExpiredSession(session.serverUrl, session.token, session.workspaceId)) { return; }
    hilog.warn(DOMAIN, 'QinghuiExternal', 'session unauthorized; external cache cleared');
    this.subscriptions = [];
    this.editorOpen = false;
    this.confirmOpen = false;
    this.infoOpen = false;
    this.colorEditTarget = undefined;
    this.session = await ExternalCalendarSession.load();
    this.statusMessage = '登录已失效，请返回“同步与备份”重新登录。';
    this.statusTone = 'danger';
  }

  private statusColor(): string {
    if (this.statusTone === 'success') {
      return qhColors(this.dark).green;
    }
    if (this.statusTone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    if (this.statusTone === 'primary') {
      return qhColors(this.dark).primary;
    }
    return qhColors(this.dark).mutedStrong;
  }

  private isBusy(): boolean {
    return this.busySubscriptionId.length > 0 || this.editorBusy || this.remoteLoading;
  }

  private openCreate(): void {
    if (!this.session.authenticated) {
      this.statusMessage = this.session.error.length > 0
        ? this.session.error
        : '请先登录清辉服务器。';
      this.statusTone = 'danger';
      return;
    }
    this.form = new ExternalSubscriptionForm(
      'ics',
      '',
      '',
      '',
      '',
      qhColors(this.dark).primary,
      true
    );
    this.formErrors = new ExternalSubscriptionFormErrors();
    this.editorError = '';
    this.editorOpen = true;
  }

  private closeEditor(): void {
    if (this.editorBusy) {
      return;
    }
    this.editorOpen = false;
    this.editorError = '';
    this.form.password = '';
  }

  private canSubmit(): boolean {
    return !validateExternalSubscriptionForm(this.form, false).hasError();
  }

  private writePayload(): ExternalSubscriptionWriteJson {
    return {
      kind: this.form.kind === 'caldav' ? 'caldav' : 'ics',
      name: this.form.name.trim() || this.form.url.trim().replace(/^[a-z]+:\/\//i, '').split('/')[0],
      url: this.form.url.trim(),
      username: this.form.username.trim(),
      password: this.form.password,
      color: normalizeExternalColor(this.form.color),
      enabled: this.form.enabled
    };
  }

  private async saveEditor(): Promise<void> {
    if (this.editorBusy) {
      return;
    }
    const errors = validateExternalSubscriptionForm(this.form, false);
    this.formErrors = errors;
    if (errors.hasError()) {
      return;
    }
    this.editorBusy = true;
    this.editorError = '';
    const session = this.session;
    try {
      const client = this.client(session);
      const saved = await client.createSubscription(session.token, this.writePayload());
      await ExternalCalendarCache.shared().upsertSubscription(
        session.workspaceId,
        saved
      );
      this.subscriptions = upsertExternalSubscription(this.subscriptions, saved);
      this.form.password = '';
      this.editorOpen = false;
      hilog.info(DOMAIN, 'QinghuiExternal',
        'subscription saved kind=%{public}s calendars=%{public}d',
        saved.kind, saved.calendars.length);
      this.statusMessage = `已添加「${saved.name}」。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized(session);
      } else {
        this.editorError = externalHttpErrorUserMessage(
          error,
          '新增订阅'
        );
      }
    } finally {
      this.editorBusy = false;
    }
  }

  private async refreshSubscription(subscription: ExternalCalendarSubscription): Promise<void> {
    if (this.isBusy()) {
      return;
    }
    this.busySubscriptionId = subscription.id;
    this.statusMessage = `正在刷新「${subscription.name}」…`;
    this.statusTone = 'primary';
    const session = this.session;
    try {
      const saved = await this.client(session).refreshSubscription(
        session.token,
        subscription.id
      );
      await ExternalCalendarCache.shared().upsertSubscription(session.workspaceId, saved);
      await ExternalCalendarCache.shared().clearSubscriptionEventsAndWindows(
        session.workspaceId,
        saved.id
      );
      this.subscriptions = upsertExternalSubscription(this.subscriptions, saved);
      hilog.info(DOMAIN, 'QinghuiExternal',
        'subscription refresh ok status=%{public}s calendars=%{public}d',
        saved.status, saved.calendars.length);
      this.statusMessage = `已刷新「${saved.name}」，日历窗口会重新读取。`;
      this.statusTone = externalSubscriptionStatus(saved) === ExternalSubscriptionStatus.error
        ? 'warning'
        : 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized(session);
      } else {
        hilog.warn(DOMAIN, 'QinghuiExternal',
          'subscription refresh failed kind=%{public}s', externalHttpErrorKind(error));
        const message = externalHttpErrorUserMessage(error, '刷新订阅');
        await this.markSubscriptionError(subscription.id, message);
        this.statusMessage = `「${subscription.name}」刷新失败，其他订阅和旧缓存不受影响。`;
        this.statusTone = 'warning';
      }
    } finally {
      this.busySubscriptionId = '';
    }
  }

  private async markSubscriptionError(id: string, message: string): Promise<void> {
    for (let index = 0; index < this.subscriptions.length; index += 1) {
      if (this.subscriptions[index].id !== id) {
        continue;
      }
      const updated = this.subscriptions[index].clone();
      updated.status = ExternalSubscriptionStatus.error;
      updated.lastError = message;
      try {
        await ExternalCalendarCache.shared().upsertSubscription(
          this.session.workspaceId,
          updated
        );
      } catch (error) {
      }
      this.subscriptions = upsertExternalSubscription(this.subscriptions, updated);
      return;
    }
  }

  private requestDelete(subscription: ExternalCalendarSubscription): void {
    this.confirmTargetId = subscription.id;
    this.confirmTargetName = subscription.name;
    this.confirmOpen = true;
  }

  private async updateSubscriptionColor(color: string): Promise<void> {
    const subscription = this.colorEditTarget;
    if (subscription === undefined || this.isBusy()) {
      return;
    }
    this.busySubscriptionId = subscription.id;
    const session = this.session;
    try {
      const saved = await this.client(session).patchSubscription(
        session.token,
        subscription.id,
        { color: normalizeExternalColor(color) }
      );
      await ExternalCalendarCache.shared().upsertSubscription(
        session.workspaceId,
        saved
      );
      this.subscriptions = upsertExternalSubscription(this.subscriptions, saved);
      this.colorEditTarget = undefined;
      this.statusMessage = `已更新「${saved.name}」的日历颜色。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized(session);
      } else {
        this.statusMessage = externalHttpErrorUserMessage(error, '更新订阅颜色');
        this.statusTone = 'danger';
      }
    } finally {
      this.busySubscriptionId = '';
    }
  }

  private confirmDelete(): void {
    this.confirmOpen = false;
    this.deleteSubscription(this.confirmTargetId, this.confirmTargetName);
  }

  private async deleteSubscription(id: string, name: string): Promise<void> {
    if (this.isBusy()) {
      return;
    }
    this.busySubscriptionId = id;
    const session = this.session;
    try {
      await this.client(session).deleteSubscription(session.token, id);
      await ExternalCalendarCache.shared().deleteSubscription(session.workspaceId, id);
      hilog.info(DOMAIN, 'QinghuiExternal', 'subscription cache deleted');
      this.subscriptions = removeExternalSubscription(this.subscriptions, id);
      this.statusMessage = `已删除订阅「${name}」，远端日历没有被删除。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized(session);
      } else {
        this.statusMessage = externalHttpErrorUserMessage(error, '删除订阅');
        this.statusTone = 'danger';
      }
    } finally {
      this.busySubscriptionId = '';
    }
  }

  @Builder
  statusCard() {
    Column({ space: QhSpacing.xs }) {
      Row() {
        Text('只读日历').layoutWeight(1).fontSize(QhType.titleSmallSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhIconButton({ icon: 'info', label: '关于只读日历', dark: this.dark, onTap: () => { this.infoOpen = true; } })
      }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.xs })
        .borderRadius(qhRole('external', 'card').radius).backgroundColor(qhColors(this.dark).surface)
      if (this.statusMessage && this.statusTone !== 'success') {
        Row() {
          Text(this.statusMessage).layoutWeight(1).fontSize(QhType.bodySmallSize).fontColor(this.statusColor())
          if (this.session.authenticated && this.statusTone === 'warning') {
            QhTextButton({ label: '重试', dark: this.dark, onTap: () => { this.fetchSubscriptions(true); } })
          }
        }.width('100%')
      }
    }.width('100%')
  }

  @Builder
  emptyState() {
    Column() {
      if (!this.session.authenticated) {
        Text('请先在“同步与备份”中配置清辉服务器。外部日历凭据和拉取任务都由服务器统一处理。')
          .width('100%')
          .padding(QhSpacing.md)
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontColor(qhColors(this.dark).ink)
          .backgroundColor(qhColors(this.dark).redSoft)
          .borderRadius(16)
      } else if (this.loading || this.remoteLoading) {
        QhEmptyState({
          dark: this.dark,
          title: '正在读取外部日历',
          body: '缓存会立即显示；网络刷新不会阻塞本机任务。',
          iconKind: 'refresh',
          emptyHeight: 220
        })
      } else {
        QhEmptyState({
          dark: this.dark,
          title: '还没有外部日历',
          body: '添加公开 ICS 链接，或连接支持 CalDAV 的日历账户。',
          iconKind: 'calendar',
          emptyHeight: 240
        })
      }
    }
    .width('100%')
    .padding(QhSpacing.md)
  }

  @Builder
  subscriptionList() {
    Column({ space: QhSpacing.sm }) {
      if (this.subscriptions.length === 0) {
        this.emptyState()
      } else {
        ForEach(this.subscriptions, (subscription: ExternalCalendarSubscription) => {
          ExternalCalendarSubscriptionCard({
            subscription: subscription,
            dark: this.dark,
            busy: this.isBusy(),
            onEdit: () => { this.colorEditTarget = subscription; },
            onRefresh: () => { this.refreshSubscription(subscription); },
            onDelete: () => { this.requestDelete(subscription); }
          })
        }, (row: ExternalCalendarSubscription) => JSON.stringify(row))
        Row().height(72)
      }
    }
    .width('100%')
  }

  @Builder
  pageBody() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        ForEach(qhOrder('external'), (slot: string) => {
          if (slot === 'detail') { this.statusCard() }
          else { this.subscriptionList() }
        }, (slot: string) => slot)
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xxl })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  infoBody() {
    Text('清辉服务器支持 ICS、WebCal 和 CalDAV。订阅的日程只在日历中显示。')
      .width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  confirmBody() {
    Text(`删除“${this.confirmTargetName}”及其本机缓存。不会修改远端日历。`)
      .width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        QhTopBar({
          title: QhInteractionRules.settingsHomeLabel('externalCalendars'),
          dark: this.dark,
          showBack: true,
          showSearch: false,
          showMore: false,
          boldTitle: true,
          showAdd: false,
          onBack: () => {
            this.onClose();
          }
        })
        this.pageBody()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.session.authenticated) {
        QhFloatingActionButton({ dark: this.dark, label: '添加订阅', isEnabled: !this.isBusy(), onTap: () => { this.openCreate(); } })
          .margin({ right: QhSpacing.md, bottom: QhSpacing.md })
      }
      if (this.infoOpen) {
        QhContentDialog({ page: 'external', title: '只读日历', dark: this.dark, body: () => { this.infoBody() },
          onPrimary: () => { this.infoOpen = false; }, onDismiss: () => { this.infoOpen = false; } })
      }
      if (this.colorEditTarget !== undefined) {
        QhContentDialog({
          page: 'external',
          title: '编辑日历颜色',
          dark: this.dark,
          primaryLabel: '取消',
          body: () => { this.colorEditorBody() },
          onPrimary: () => { this.colorEditTarget = undefined; },
          onDismiss: () => { this.colorEditTarget = undefined; }
        })
      }
      if (this.editorOpen) {
        ExternalCalendarCreateDialog({
          dark: this.dark,
          busy: this.editorBusy,
          errorText: this.editorError,
          canSave: this.canSubmit(),
          form: this.form,
          formErrors: this.formErrors,
          onClose: () => {
            this.closeEditor();
          },
          onFormChange: (form: ExternalSubscriptionForm) => {
            this.form = form;
            this.formErrors = new ExternalSubscriptionFormErrors();
          },
          onSave: () => {
            this.saveEditor();
          }
        })
      }
      if (this.confirmOpen) {
        QhContentDialog({ page: 'external', title: '删除外部日历订阅？', dark: this.dark, body: () => { this.confirmBody() },
          primaryLabel: '删除', primaryTone: 'danger', secondaryLabel: '取消', onPrimary: () => { this.confirmDelete(); },
          onSecondary: () => { this.confirmOpen = false; }, onDismiss: () => { this.confirmOpen = false; } })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }

  @Builder
  colorEditorBody() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
      ForEach(QH_EXTERNAL_CALENDAR_COLORS, (color: string) => {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor(color)
          if (this.colorEditTarget !== undefined &&
            normalizeExternalColor(this.colorEditTarget.color) === color) {
            QhIcon({ name: 'check', color: qhColors(this.dark).onPrimary, iconSize: 18 })
          }
        }
        .width(52)
        .height(52)
        .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        .focusable(true)
        .onClick(() => { this.updateSubscriptionColor(color); })
        .accessibilityText(`选择颜色 ${color}`)
      }, (color: string) => color)
    }
    .width('100%')
  }
}
