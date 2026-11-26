import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import {
  QhButton,
  QhTextButton
} from '../components/QhPrimitives';
import { QhDialog } from '../components/QhFeedback';
import { QhEmptyState } from '../components/QhBusiness';
import { QhIcon } from '../components/QhIcon';
import {
  ExternalCalendarInfo,
  ExternalCalendarSessionState,
  ExternalCalendarSubscription,
  ExternalCalendarPatchJson,
  ExternalSubscriptionForm,
  ExternalSubscriptionFormErrors,
  ExternalSubscriptionPatchJson,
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
  externalSubscriptionStatus,
  ExternalErrorKind,
  ExternalSubscriptionStatus,
  normalizeExternalColor,
  removeExternalSubscription,
  upsertExternalSubscription,
  validateExternalSubscriptionForm
} from '../data/ExternalCalendarLogic';
import { publishExternalCalendarChanged } from '../data/ExternalCalendarChangeBus';
import { SyncEngine } from '../data/SyncEngine';
import { ExternalCalendarEditorSheet } from '../components/ExternalCalendarEditorSheet';
import { ExternalCalendarSubscriptionCard } from '../components/ExternalCalendarSubscriptionCard';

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
  @Local calendarBusyKey: string = '';
  @Local expandedSubscriptionId: string = '';
  @Local editorOpen: boolean = false;
  @Local editorEdit: boolean = false;
  @Local editorTargetId: string = '';
  @Local editorBusy: boolean = false;
  @Local editorError: string = '';
  @Local form: ExternalSubscriptionForm = new ExternalSubscriptionForm();
  @Local formErrors: ExternalSubscriptionFormErrors = new ExternalSubscriptionFormErrors();
  @Local confirmOpen: boolean = false;
  @Local confirmMode: string = '';
  @Local confirmTargetId: string = '';
  @Local confirmTargetName: string = '';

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

  private client(): ExternalCalendarHttpClient {
    return new ExternalCalendarHttpClient(this.session.serverUrl, this.session.deviceId);
  }

  private async fetchSubscriptions(showSuccess: boolean): Promise<void> {
    if (!this.session.authenticated || this.remoteLoading) {
      return;
    }
    this.remoteLoading = true;
    try {
      const rows = await this.client().listSubscriptions(this.session.token);
      await ExternalCalendarCache.shared().saveSubscriptions(this.session.workspaceId, rows);
      this.subscriptions = rows;
      hilog.info(DOMAIN, 'QinghuiExternal',
        'subscriptions refresh ok count=%{public}d', rows.length);
      if (showSuccess || rows.length > 0) {
        this.statusMessage = `已同步 ${rows.length} 个外部日历订阅。`;
        this.statusTone = 'success';
      } else {
        this.statusMessage = '服务器已连接，还没有外部日历订阅。';
        this.statusTone = 'muted';
      }
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized();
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

  private async handleUnauthorized(): Promise<void> {
    await SyncEngine.shared().invalidateExpiredSession();
    hilog.warn(DOMAIN, 'QinghuiExternal', 'session unauthorized; external cache cleared');
    this.subscriptions = [];
    this.expandedSubscriptionId = '';
    this.editorOpen = false;
    this.confirmOpen = false;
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

  private isBusy(subscriptionId: string): boolean {
    return this.busySubscriptionId === subscriptionId ||
      this.calendarBusyKey.startsWith(`${subscriptionId}:`);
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
    this.editorEdit = false;
    this.editorTargetId = '';
    this.editorError = '';
    this.editorOpen = true;
  }

  private openEdit(subscription: ExternalCalendarSubscription): void {
    if (!this.session.authenticated) {
      this.statusMessage = '编辑订阅前需要连接清辉服务器。';
      this.statusTone = 'danger';
      return;
    }
    this.form = new ExternalSubscriptionForm(
      subscription.kind,
      subscription.name,
      '',
      '',
      '',
      subscription.color,
      subscription.enabled
    );
    this.formErrors = new ExternalSubscriptionFormErrors();
    this.editorEdit = true;
    this.editorTargetId = subscription.id;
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
    if (this.form.name.trim().length === 0) {
      return false;
    }
    if (!this.editorEdit && this.form.url.trim().length === 0) {
      return false;
    }
    if (!this.editorEdit && this.form.kind === 'caldav' &&
      (this.form.username.trim().length === 0 || this.form.password.length === 0)) {
      return false;
    }
    return true;
  }

  private writePayload(): ExternalSubscriptionWriteJson {
    return {
      kind: this.form.kind === 'caldav' ? 'caldav' : 'ics',
      name: this.form.name.trim(),
      url: this.form.url.trim(),
      username: this.form.username.trim(),
      password: this.form.password,
      color: normalizeExternalColor(this.form.color),
      enabled: this.form.enabled
    };
  }

  private patchPayload(): ExternalSubscriptionPatchJson {
    const payload: ExternalSubscriptionPatchJson = {
      name: this.form.name.trim(),
      color: normalizeExternalColor(this.form.color),
      enabled: this.form.enabled
    };
    if (this.form.url.trim().length > 0) {
      payload.url = this.form.url.trim();
    }
    if (this.form.username.trim().length > 0) {
      payload.username = this.form.username.trim();
    }
    if (this.form.password.length > 0) {
      payload.password = this.form.password;
    }
    return payload;
  }

  private async saveEditor(): Promise<void> {
    if (this.editorBusy) {
      return;
    }
    const errors = validateExternalSubscriptionForm(this.form, this.editorEdit);
    this.formErrors = errors;
    if (errors.hasError()) {
      return;
    }
    this.editorBusy = true;
    this.editorError = '';
    try {
      const client = this.client();
      const saved = this.editorEdit
        ? await client.patchSubscription(
          this.session.token,
          this.editorTargetId,
          this.patchPayload()
        )
        : await client.createSubscription(this.session.token, this.writePayload());
      await ExternalCalendarCache.shared().upsertSubscription(
        this.session.workspaceId,
        saved
      );
      if (this.editorEdit) {
        await ExternalCalendarCache.shared().clearSubscriptionEventsAndWindows(
          this.session.workspaceId,
          saved.id
        );
      }
      this.subscriptions = upsertExternalSubscription(this.subscriptions, saved);
      this.form.password = '';
      this.editorOpen = false;
      hilog.info(DOMAIN, 'QinghuiExternal',
        'subscription saved kind=%{public}s calendars=%{public}d',
        saved.kind, saved.calendars.length);
      this.statusMessage = this.editorEdit
        ? `已更新「${saved.name}」，正在重新读取只读日程。`
        : `已新增「${saved.name}」，正在准备只读日程。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized();
      } else {
        this.editorError = externalHttpErrorUserMessage(
          error,
          this.editorEdit ? '更新订阅' : '新增订阅'
        );
      }
    } finally {
      this.editorBusy = false;
    }
  }

  private async refreshSubscription(subscription: ExternalCalendarSubscription): Promise<void> {
    if (this.isBusy(subscription.id)) {
      return;
    }
    this.busySubscriptionId = subscription.id;
    this.statusMessage = `正在刷新「${subscription.name}」…`;
    this.statusTone = 'primary';
    try {
      const saved = await this.client().refreshSubscription(
        this.session.token,
        subscription.id
      );
      await ExternalCalendarCache.shared().upsertSubscription(this.session.workspaceId, saved);
      await ExternalCalendarCache.shared().clearSubscriptionEventsAndWindows(
        this.session.workspaceId,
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
        await this.handleUnauthorized();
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

  private requestToggle(subscription: ExternalCalendarSubscription, enabled: boolean): void {
    if (!enabled) {
      this.confirmMode = 'disable';
      this.confirmTargetId = subscription.id;
      this.confirmTargetName = subscription.name;
      this.confirmOpen = true;
      return;
    }
    this.setSubscriptionEnabled(subscription, true);
  }

  private async setSubscriptionEnabled(
    subscription: ExternalCalendarSubscription,
    enabled: boolean
  ): Promise<void> {
    if (this.isBusy(subscription.id)) {
      return;
    }
    this.busySubscriptionId = subscription.id;
    const payload: ExternalSubscriptionPatchJson = {
      enabled: enabled
    };
    try {
      const saved = await this.client().patchSubscription(
        this.session.token,
        subscription.id,
        payload
      );
      await ExternalCalendarCache.shared().upsertSubscription(this.session.workspaceId, saved);
      await ExternalCalendarCache.shared().clearSubscriptionEventsAndWindows(
        this.session.workspaceId,
        saved.id
      );
      this.subscriptions = upsertExternalSubscription(this.subscriptions, saved);
      this.statusMessage = enabled
        ? `已启用「${saved.name}」。`
        : `已停用「${saved.name}」，远端日历没有被删除。`;
      this.statusTone = enabled ? 'success' : 'muted';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized();
      } else {
        this.statusMessage = externalHttpErrorUserMessage(error, enabled ? '启用订阅' : '停用订阅');
        this.statusTone = 'danger';
      }
    } finally {
      this.busySubscriptionId = '';
    }
  }

  private requestDelete(subscription: ExternalCalendarSubscription): void {
    this.confirmMode = 'delete';
    this.confirmTargetId = subscription.id;
    this.confirmTargetName = subscription.name;
    this.confirmOpen = true;
  }

  private async applyConfirm(): Promise<void> {
    const mode = this.confirmMode;
    const id = this.confirmTargetId;
    const name = this.confirmTargetName;
    this.confirmOpen = false;
    if (id.length === 0) {
      return;
    }
    if (mode === 'delete') {
      await this.deleteSubscription(id, name);
    } else if (mode === 'disable') {
      const subscription = this.subscriptions.find((item: ExternalCalendarSubscription) =>
        item.id === id);
      if (subscription !== undefined) {
        await this.setSubscriptionEnabled(subscription, false);
      }
    }
    this.confirmTargetId = '';
    this.confirmTargetName = '';
    this.confirmMode = '';
  }

  private async deleteSubscription(id: string, name: string): Promise<void> {
    if (this.isBusy(id)) {
      return;
    }
    this.busySubscriptionId = id;
    try {
      await this.client().deleteSubscription(this.session.token, id);
      await ExternalCalendarCache.shared().deleteSubscription(this.session.workspaceId, id);
      hilog.info(DOMAIN, 'QinghuiExternal', 'subscription cache deleted');
      this.subscriptions = removeExternalSubscription(this.subscriptions, id);
      if (this.expandedSubscriptionId === id) {
        this.expandedSubscriptionId = '';
      }
      this.statusMessage = `已删除订阅「${name}」，远端日历没有被删除。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized();
      } else {
        this.statusMessage = externalHttpErrorUserMessage(error, '删除订阅');
        this.statusTone = 'danger';
      }
    } finally {
      this.busySubscriptionId = '';
    }
  }

  private async toggleCalendar(
    subscription: ExternalCalendarSubscription,
    calendar: ExternalCalendarInfo,
    enabled: boolean
  ): Promise<void> {
    const key = `${subscription.id}:${calendar.id}`;
    if (this.calendarBusyKey.length > 0) {
      return;
    }
    this.calendarBusyKey = key;
    const payload: ExternalCalendarPatchJson = {
      enabled: enabled
    };
    try {
      const savedCalendar = await this.client().patchCalendar(
        this.session.token,
        subscription.id,
        calendar.id,
        payload
      );
      const updated = subscription.clone();
      updated.calendars = updated.calendars.map((item: ExternalCalendarInfo) =>
        item.id === savedCalendar.id ? savedCalendar : item);
      await ExternalCalendarCache.shared().upsertSubscription(this.session.workspaceId, updated);
      await ExternalCalendarCache.shared().clearSubscriptionEventsAndWindows(
        this.session.workspaceId,
        subscription.id
      );
      this.subscriptions = upsertExternalSubscription(this.subscriptions, updated);
      this.statusMessage = enabled
        ? `已显示子日历「${savedCalendar.name}」。`
        : `已隐藏子日历「${savedCalendar.name}」，服务器数据仍保留。`;
      this.statusTone = 'success';
      publishExternalCalendarChanged();
    } catch (error) {
      if (externalHttpErrorKind(error) === ExternalErrorKind.unauthorized) {
        await this.handleUnauthorized();
      } else {
        this.statusMessage = externalHttpErrorUserMessage(error, '更新子日历');
        this.statusTone = 'danger';
      }
    } finally {
      this.calendarBusyKey = '';
    }
  }

  private toggleExpanded(subscriptionId: string): void {
    this.expandedSubscriptionId = this.expandedSubscriptionId === subscriptionId
      ? ''
      : subscriptionId;
  }

  @Builder
  statusCard() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.sm }) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(42)
            .height(42)
            .borderRadius(14)
            .backgroundColor(this.session.authenticated
              ? qhColors(this.dark).greenSoft
              : qhColors(this.dark).redSoft)
          QhIcon({
            name: this.remoteLoading ? 'refresh' : 'calendar',
            color: this.session.authenticated
              ? qhColors(this.dark).green
              : qhColors(this.dark).highRed,
            iconSize: 23
          })
        }
        Column({ space: 2 }) {
          Text(this.session.authenticated ? `${this.subscriptions.length} 个订阅` : '需要登录')
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text(this.statusMessage.length > 0
            ? this.statusMessage
            : '服务器负责抓取与展开，客户端只保存标准化只读日程。')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(this.statusColor())
            .lineHeight(QhType.bodySmallLine)
            .maxLines(3)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      if (this.session.authenticated) {
        Row({ space: QhSpacing.xs }) {
          Text('外部日程独立缓存，不进入任务表')
            .layoutWeight(1)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(2)
          QhTextButton({
            label: this.remoteLoading ? '读取中' : '重新读取',
            dark: this.dark,
            isEnabled: !this.remoteLoading,
            onTap: () => {
              this.fetchSubscriptions(true);
            }
          })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('external', 'card').radius)
  }

  @Builder
  emptyState() {
    Column() {
      if (!this.session.authenticated) {
        QhEmptyState({
          dark: this.dark,
          title: '需要登录清辉服务器',
          body: '请返回设置，在“同步与备份”登录后再添加外部日历。',
          iconKind: 'cloud_sync',
          emptyHeight: 240,
          tone: 'danger'
        })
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
          body: '可添加公开 ICS / WebCal 地址，或使用 CalDAV 账号连接服务器日历。',
          iconKind: 'calendar',
          emptyHeight: 240
        })
        QhButton({
          label: '添加订阅',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.openCreate();
          }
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
            busy: this.isBusy(subscription.id),
            calendarBusyKey: this.calendarBusyKey,
            expanded: this.expandedSubscriptionId === subscription.id,
            onToggleSubscription: (enabled: boolean) => {
              this.requestToggle(subscription, enabled);
            },
            onRefresh: () => {
              this.refreshSubscription(subscription);
            },
            onEdit: () => {
              this.openEdit(subscription);
            },
            onDelete: () => {
              this.requestDelete(subscription);
            },
            onToggleExpanded: () => {
              this.toggleExpanded(subscription.id);
            },
            onToggleCalendar: (calendar: ExternalCalendarInfo, enabled: boolean) => {
              this.toggleCalendar(subscription, calendar, enabled);
            }
          })
        }, (subscription: ExternalCalendarSubscription) =>
          `${subscription.id}-${subscription.enabled}-${subscription.status}-${
            subscription.lastSyncedAt}-${subscription.calendars.length}-${
            this.expandedSubscriptionId === subscription.id}-${
            this.busySubscriptionId === subscription.id}`)
        QhButton({
          label: '添加外部日历',
          tone: 'secondary',
          dark: this.dark,
          stretch: true,
          isEnabled: this.session.authenticated,
          onTap: () => {
            this.openCreate();
          }
        })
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
  confirmOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.confirmOpen = false;
        })
      QhDialog({
        dark: this.dark,
        title: this.confirmMode === 'delete' ? '删除外部日历订阅？' : '停用外部日历订阅？',
        body: this.confirmMode === 'delete'
          ? `将从服务器和本机缓存移除「${this.confirmTargetName}」，不会删除远端日历或其中的日程。`
          : `「${this.confirmTargetName}」将停止服务器刷新，并从日历视图隐藏；远端日历不会被删除。`,
        confirmLabel: this.confirmMode === 'delete' ? '删除订阅' : '确认停用',
        cancelLabel: '取消',
        onCancel: () => {
          this.confirmOpen = false;
        },
        onConfirm: () => {
          this.applyConfirm();
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      Column() {
        QhTopBar({
          title: '外部日历订阅',
          dark: this.dark,
          showBack: true,
          showSearch: false,
          showMore: false,
          boldTitle: true,
          showAdd: true,
          onBack: () => {
            this.onClose();
          },
          onAdd: () => {
            this.openCreate();
          }
        })
        this.pageBody()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.editorOpen) {
        ExternalCalendarEditorSheet({
          dark: this.dark,
          edit: this.editorEdit,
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
        this.confirmOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}
