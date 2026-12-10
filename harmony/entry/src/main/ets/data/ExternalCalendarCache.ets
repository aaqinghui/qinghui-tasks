// Separate RDB store (qinghui_external_calendar.db, schema v2) for external calendar data, kept
// apart from task tables so subscription reads never leak into task sync or stats. Events are
// cached per workspace and per fetched window; replaceWindowEvents swaps a window atomically and
// hasFreshWindow enforces the TTL. Schema v2 adds source_url; the v1 upgrade is an in-place,
// re-runnable ALTER guarded in open(). Counterpart: Android ExternalCalendarSyncClient.kt.
import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import {
  ExternalCalendarEvent,
  ExternalCalendarInfo,
  ExternalCalendarSubscription,
  ExternalEventWindow
} from './ExternalCalendarModels';
import {
  externalCacheShouldClear,
  externalEventIdentity,
  externalSubscriptionIdsToPrune,
  EXTERNAL_CALENDAR_CACHE_TTL_MS,
  EXTERNAL_CALENDAR_MAX_EVENTS
} from './ExternalCalendarLogic';

const DATABASE_NAME: string = 'qinghui_external_calendar.db';
const DATABASE_VERSION: number = 2;
const OWNER_WORKSPACE_KEY: string = 'owner_workspace_id';

interface CachedCalendarJson {
  id?: string;
  name?: string;
  description?: string;
  color?: string;
  enabled?: boolean;
  readOnly?: boolean;
  updatedAt?: string;
}

function calendarsJson(calendars: ExternalCalendarInfo[]): string {
  return JSON.stringify(calendars.map((calendar: ExternalCalendarInfo) => {
    const row: CachedCalendarJson = {
      id: calendar.id,
      name: calendar.name,
      description: calendar.description,
      color: calendar.color,
      enabled: calendar.enabled,
      readOnly: calendar.readOnly,
      updatedAt: calendar.updatedAt
    };
    return row;
  }));
}

function calendarsFromJson(raw: string): ExternalCalendarInfo[] {
  try {
    const rows = JSON.parse(raw) as CachedCalendarJson[];
    if (!Array.isArray(rows)) {
      return [];
    }
    const result: ExternalCalendarInfo[] = [];
    rows.forEach((row: CachedCalendarJson) => {
      if (typeof row.id !== 'string' || row.id.length === 0) {
        return;
      }
      result.push(new ExternalCalendarInfo(
        row.id,
        typeof row.name === 'string' ? row.name : '',
        typeof row.description === 'string' ? row.description : '',
        typeof row.color === 'string' ? row.color : '#5479D4',
        row.enabled !== false,
        row.readOnly !== false,
        typeof row.updatedAt === 'string' ? row.updatedAt : ''
      ));
    });
    return result;
  } catch (error) {
    return [];
  }
}

export class ExternalCalendarCache {
  private static instance: ExternalCalendarCache | undefined = undefined;
  private store: relationalStore.RdbStore | undefined = undefined;
  private initializing: Promise<void> | undefined = undefined;

  static shared(): ExternalCalendarCache {
    if (ExternalCalendarCache.instance === undefined) {
      ExternalCalendarCache.instance = new ExternalCalendarCache();
    }
    return ExternalCalendarCache.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    if (this.initializing !== undefined) {
      await this.initializing;
      return;
    }
    this.initializing = this.open(context);
    try {
      await this.initializing;
    } finally {
      this.initializing = undefined;
    }
  }

  private async open(context: common.Context): Promise<void> {
    const store = await relationalStore.getRdbStore(context, {
      name: DATABASE_NAME,
      securityLevel: relationalStore.SecurityLevel.S2
    });
    if (store.version < DATABASE_VERSION) {
      const transaction = await store.createTransaction({ transactionType: relationalStore.TransactionType.IMMEDIATE });
      try {
        // Inspect the old schema on the writing connection before creating any v2 tables.
        const fields = await transaction.querySql(
          "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'external_events' " +
          "AND NOT EXISTS (SELECT 1 FROM pragma_table_info('external_events') WHERE name = 'source_url')"
        );
        let addSourceUrl: boolean = false;
        try { addSourceUrl = fields.goToNextRow(); } finally { fields.close(); }
        await this.createSchema(transaction);
        if (addSourceUrl) {
          await transaction.execute("ALTER TABLE external_events ADD COLUMN source_url TEXT NOT NULL DEFAULT ''");
        }
        await transaction.commit();
      } catch (error) {
        await transaction.rollback().catch(() => {});
        throw error as Error;
      }
      store.version = DATABASE_VERSION;
    }
    // Only stamp the version after the migration transaction commits; a failed upgrade retries
    // from the old version on the next open.
    this.store = store;
  }

  private async createSchema(transaction: relationalStore.Transaction): Promise<void> {
    await transaction.execute(
      `CREATE TABLE IF NOT EXISTS external_cache_meta (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL
      )`
    );
    await transaction.execute(
      `CREATE TABLE IF NOT EXISTS external_subscriptions (
        id TEXT PRIMARY KEY NOT NULL,
        workspace_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        color TEXT NOT NULL,
        enabled INTEGER NOT NULL,
        status TEXT NOT NULL,
        last_error TEXT NOT NULL,
        last_synced_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        calendars_json TEXT NOT NULL,
        cached_at INTEGER NOT NULL
      )`
    );
    await transaction.execute(
      'CREATE INDEX IF NOT EXISTS idx_external_subscriptions_workspace ' +
      'ON external_subscriptions(workspace_id)'
    );
    await transaction.execute(
      `CREATE TABLE IF NOT EXISTS external_events (
        event_key TEXT PRIMARY KEY NOT NULL,
        workspace_id TEXT NOT NULL,
        event_id TEXT NOT NULL,
        subscription_id TEXT NOT NULL,
        calendar_id TEXT NOT NULL,
        calendar_name TEXT NOT NULL,
        calendar_color TEXT NOT NULL,
        uid TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        location TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        all_day INTEGER NOT NULL,
        timezone TEXT NOT NULL,
        status TEXT NOT NULL,
        source_name TEXT NOT NULL,
        source_url TEXT NOT NULL DEFAULT '',
        recurring INTEGER NOT NULL,
        cached_at INTEGER NOT NULL
      )`
    );
    await transaction.execute(
      'CREATE INDEX IF NOT EXISTS idx_external_events_workspace_range ' +
      'ON external_events(workspace_id, start_date, end_date)'
    );
    await transaction.execute(
      'CREATE INDEX IF NOT EXISTS idx_external_events_subscription ' +
      'ON external_events(workspace_id, subscription_id)'
    );
    await transaction.execute(
      `CREATE TABLE IF NOT EXISTS external_cache_windows (
        workspace_id TEXT NOT NULL,
        from_date TEXT NOT NULL,
        to_date TEXT NOT NULL,
        fetched_at INTEGER NOT NULL,
        PRIMARY KEY (workspace_id, from_date, to_date)
      )`
    );
  }

  private requireStore(): relationalStore.RdbStore {
    if (this.store === undefined) {
      throw new Error('ExternalCalendarCache is not initialized');
    }
    return this.store;
  }

  private async ensureWorkspace(workspaceId: string): Promise<void> {
    if (workspaceId.length === 0) {
      return;
    }
    const store = this.requireStore();
    const result = await store.querySql(
      'SELECT value FROM external_cache_meta WHERE key = ?',
      [OWNER_WORKSPACE_KEY]
    );
    let owner = '';
    if (result.goToNextRow()) {
      owner = result.getString(result.getColumnIndex('value'));
    }
    if (externalCacheShouldClear(owner, workspaceId)) {
      await this.clearAll();
    }
    // The first workspace that writes owns the cache; switching accounts wipes it instead of
    // mixing rows from two workspaces.
    await store.executeSql(
      `INSERT INTO external_cache_meta (key, value)
       VALUES (?, ?)
       ON CONFLICT(key) DO UPDATE SET value = excluded.value`,
      [OWNER_WORKSPACE_KEY, workspaceId]
    );
  }

  private subscriptionValues(
    workspaceId: string,
    subscription: ExternalCalendarSubscription,
    cachedAt: number
  ): relationalStore.ValuesBucket {
    return {
      id: subscription.id,
      workspace_id: workspaceId,
      kind: subscription.kind,
      name: subscription.name,
      color: subscription.color,
      enabled: subscription.enabled ? 1 : 0,
      status: subscription.status,
      last_error: subscription.lastError,
      last_synced_at: subscription.lastSyncedAt,
      created_at: subscription.createdAt,
      updated_at: subscription.updatedAt,
      calendars_json: calendarsJson(subscription.calendars),
      cached_at: cachedAt
    };
  }

  private subscriptionFromResult(
    result: relationalStore.ResultSet
  ): ExternalCalendarSubscription {
    return new ExternalCalendarSubscription(
      result.getString(result.getColumnIndex('id')),
      result.getString(result.getColumnIndex('kind')),
      result.getString(result.getColumnIndex('name')),
      '',
      '',
      result.getString(result.getColumnIndex('color')),
      result.getLong(result.getColumnIndex('enabled')) === 1,
      result.getString(result.getColumnIndex('status')),
      result.getString(result.getColumnIndex('last_error')),
      result.getString(result.getColumnIndex('last_synced_at')),
      result.getString(result.getColumnIndex('created_at')),
      result.getString(result.getColumnIndex('updated_at')),
      calendarsFromJson(result.getString(result.getColumnIndex('calendars_json')))
    );
  }

  private async recolorEventRows(
    store: relationalStore.RdbStore,
    workspaceId: string,
    subscription: ExternalCalendarSubscription
  ): Promise<void> {
    await store.executeSql(
      'UPDATE external_events SET calendar_color = ? WHERE workspace_id = ? AND subscription_id = ?',
      [subscription.color, workspaceId, subscription.id]
    );
  }

  async getSubscriptions(workspaceId: string): Promise<ExternalCalendarSubscription[]> {
    if (workspaceId.length === 0) {
      return [];
    }
    await this.ensureWorkspace(workspaceId);
    const result = await this.requireStore().querySql(
      `SELECT id, kind, name, color, enabled, status, last_error, last_synced_at,
       created_at, updated_at, calendars_json
       FROM external_subscriptions
       WHERE workspace_id = ?
       ORDER BY created_at, name`,
      [workspaceId]
    );
    const subscriptions: ExternalCalendarSubscription[] = [];
    while (result.goToNextRow()) {
      subscriptions.push(this.subscriptionFromResult(result));
    }
    return subscriptions;
  }

  async saveSubscriptions(
    workspaceId: string,
    subscriptions: ExternalCalendarSubscription[]
  ): Promise<void> {
    if (workspaceId.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    const cachedAt = Date.now();
    const existing = await store.querySql(
      'SELECT id FROM external_subscriptions WHERE workspace_id = ?',
      [workspaceId]
    );
    const previousIds: string[] = [];
    while (existing.goToNextRow()) {
      previousIds.push(existing.getString(existing.getColumnIndex('id')));
    }
    const pruneIds = externalSubscriptionIdsToPrune(
      previousIds,
      subscriptions.map((item: ExternalCalendarSubscription) => item.id)
    );
    // Subscriptions missing from the server response are pruned together with their events; any
    // pruning invalidates window coverage because per-subscription rows changed.
    store.beginTransaction();
    try {
      await store.executeSql(
        'DELETE FROM external_subscriptions WHERE workspace_id = ?',
        [workspaceId]
      );
      for (let index = 0; index < subscriptions.length; index += 1) {
        await store.insert(
          'external_subscriptions',
          this.subscriptionValues(workspaceId, subscriptions[index], cachedAt)
        );
        await this.recolorEventRows(store, workspaceId, subscriptions[index]);
      }
      for (let index = 0; index < pruneIds.length; index += 1) {
        await store.executeSql(
          'DELETE FROM external_events WHERE workspace_id = ? AND subscription_id = ?',
          [workspaceId, pruneIds[index]]
        );
      }
      if (pruneIds.length > 0) {
        await store.executeSql(
          'DELETE FROM external_cache_windows WHERE workspace_id = ?',
          [workspaceId]
        );
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to cache external calendar subscriptions');
    }
  }

  async upsertSubscription(
    workspaceId: string,
    subscription: ExternalCalendarSubscription
  ): Promise<void> {
    if (workspaceId.length === 0 || subscription.id.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const values = this.subscriptionValues(workspaceId, subscription, Date.now());
    const predicates = new relationalStore.RdbPredicates('external_subscriptions');
    predicates.equalTo('id', subscription.id);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const updated = await store.update(values, predicates);
      if (updated === 0) {
        await store.insert('external_subscriptions', values);
      }
      await this.recolorEventRows(store, workspaceId, subscription);
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to cache external calendar subscription');
    }
  }

  async deleteSubscription(workspaceId: string, subscriptionId: string): Promise<void> {
    if (workspaceId.length === 0 || subscriptionId.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      await store.executeSql(
        'DELETE FROM external_events WHERE workspace_id = ? AND subscription_id = ?',
        [workspaceId, subscriptionId]
      );
      await store.executeSql(
        'DELETE FROM external_subscriptions WHERE workspace_id = ? AND id = ?',
        [workspaceId, subscriptionId]
      );
      await store.executeSql(
        'DELETE FROM external_cache_windows WHERE workspace_id = ?',
        [workspaceId]
      );
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to delete cached external calendar subscription');
    }
  }

  private eventValues(
    workspaceId: string,
    event: ExternalCalendarEvent,
    cachedAt: number
  ): relationalStore.ValuesBucket {
    return {
      source_url: event.url,
      event_key: externalEventIdentity(event),
      workspace_id: workspaceId,
      event_id: event.id,
      subscription_id: event.subscriptionId,
      calendar_id: event.calendarId,
      calendar_name: event.calendarName,
      calendar_color: event.calendarColor,
      uid: event.uid,
      title: event.title,
      description: event.description,
      location: event.location,
      start_date: event.startDate,
      end_date: event.endDate,
      start_time: event.startTime,
      end_time: event.endTime,
      all_day: event.allDay ? 1 : 0,
      timezone: event.timezone,
      status: event.status,
      source_name: event.sourceName,
      recurring: event.recurring ? 1 : 0,
      cached_at: cachedAt
    };
  }

  private eventFromResult(result: relationalStore.ResultSet): ExternalCalendarEvent {
    return new ExternalCalendarEvent(
      result.getString(result.getColumnIndex('event_id')),
      result.getString(result.getColumnIndex('subscription_id')),
      result.getString(result.getColumnIndex('calendar_id')),
      result.getString(result.getColumnIndex('calendar_name')),
      result.getString(result.getColumnIndex('calendar_color')),
      result.getString(result.getColumnIndex('uid')),
      result.getString(result.getColumnIndex('title')),
      result.getString(result.getColumnIndex('description')),
      result.getString(result.getColumnIndex('location')),
      result.getString(result.getColumnIndex('start_date')),
      result.getString(result.getColumnIndex('end_date')),
      result.getString(result.getColumnIndex('start_time')),
      result.getString(result.getColumnIndex('end_time')),
      result.getLong(result.getColumnIndex('all_day')) === 1,
      result.getString(result.getColumnIndex('timezone')),
      result.getString(result.getColumnIndex('status')),
      result.getString(result.getColumnIndex('source_name')),
      result.getLong(result.getColumnIndex('recurring')) === 1,
      result.getString(result.getColumnIndex('source_url'))
    );
  }

  async getEvents(
    workspaceId: string,
    window: ExternalEventWindow
  ): Promise<ExternalCalendarEvent[]> {
    if (workspaceId.length === 0 || !window.isValid()) {
      return [];
    }
    await this.ensureWorkspace(workspaceId);
    const result = await this.requireStore().querySql(
      `SELECT event_id, subscription_id, calendar_id, calendar_name, calendar_color,
       uid, title, description, location, start_date, end_date, start_time, end_time,
       all_day, timezone, status, source_name, recurring, source_url
       FROM external_events
       WHERE workspace_id = ? AND end_date >= ? AND start_date <= ?
       ORDER BY start_date, all_day DESC, start_time, title
       LIMIT ?`,
      [workspaceId, window.from, window.to, EXTERNAL_CALENDAR_MAX_EVENTS]
    );
    const events: ExternalCalendarEvent[] = [];
    while (result.goToNextRow()) {
      events.push(this.eventFromResult(result));
    }
    return events;
  }

  async replaceWindowEvents(
    workspaceId: string,
    window: ExternalEventWindow,
    events: ExternalCalendarEvent[]
  ): Promise<void> {
    if (workspaceId.length === 0 || !window.isValid()) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    const cachedAt = Date.now();
    // Replace the whole window in one transaction: a failed fetch must never leave a half-updated
    // range, and the window row is what hasFreshWindow trusts.
    store.beginTransaction();
    try {
      await store.executeSql(
        `DELETE FROM external_events
         WHERE workspace_id = ? AND end_date >= ? AND start_date <= ?`,
        [workspaceId, window.from, window.to]
      );
      const limit = Math.min(EXTERNAL_CALENDAR_MAX_EVENTS, events.length);
      for (let index = 0; index < limit; index += 1) {
        await store.insert(
          'external_events',
          this.eventValues(workspaceId, events[index], cachedAt)
        );
      }
      await store.executeSql(
        `INSERT INTO external_cache_windows
         (workspace_id, from_date, to_date, fetched_at)
         VALUES (?, ?, ?, ?)
         ON CONFLICT(workspace_id, from_date, to_date)
         DO UPDATE SET fetched_at = excluded.fetched_at`,
        [workspaceId, window.from, window.to, cachedAt]
      );
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to cache external calendar events');
    }
  }

  async hasFreshWindow(
    workspaceId: string,
    window: ExternalEventWindow,
    ttlMs: number = EXTERNAL_CALENDAR_CACHE_TTL_MS
  ): Promise<boolean> {
    if (workspaceId.length === 0 || !window.isValid()) {
      return false;
    }
    // A window is fresh only when a stored window fully covers the request and was fetched within
    // the TTL; partial overlap is a miss.
    await this.ensureWorkspace(workspaceId);
    const result = await this.requireStore().querySql(
      `SELECT fetched_at
       FROM external_cache_windows
       WHERE workspace_id = ? AND from_date <= ? AND to_date >= ?
       ORDER BY fetched_at DESC
       LIMIT 1`,
      [workspaceId, window.from, window.to]
    );
    if (!result.goToNextRow()) {
      return false;
    }
    const fetchedAt = result.getLong(result.getColumnIndex('fetched_at'));
    return fetchedAt > 0 && Date.now() - fetchedAt <= Math.max(0, ttlMs);
  }

  async clearEventsAndWindows(workspaceId: string): Promise<void> {
    if (workspaceId.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      await store.executeSql(
        'DELETE FROM external_events WHERE workspace_id = ?',
        [workspaceId]
      );
      await store.executeSql(
        'DELETE FROM external_cache_windows WHERE workspace_id = ?',
        [workspaceId]
      );
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to clear external calendar event cache');
    }
  }

  async clearSubscriptionEventsAndWindows(
    workspaceId: string,
    subscriptionId: string
  ): Promise<void> {
    if (workspaceId.length === 0 || subscriptionId.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      await store.executeSql(
        'DELETE FROM external_events WHERE workspace_id = ? AND subscription_id = ?',
        [workspaceId, subscriptionId]
      );
      await store.executeSql(
        'DELETE FROM external_cache_windows WHERE workspace_id = ?',
        [workspaceId]
      );
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to clear external calendar subscription cache');
    }
  }

  async clearWorkspace(workspaceId: string): Promise<void> {
    if (workspaceId.length === 0) {
      return;
    }
    await this.ensureWorkspace(workspaceId);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      await store.executeSql(
        'DELETE FROM external_events WHERE workspace_id = ?',
        [workspaceId]
      );
      await store.executeSql(
        'DELETE FROM external_cache_windows WHERE workspace_id = ?',
        [workspaceId]
      );
      await store.executeSql(
        'DELETE FROM external_subscriptions WHERE workspace_id = ?',
        [workspaceId]
      );
      await store.executeSql(
        'DELETE FROM external_cache_meta WHERE key = ?',
        [OWNER_WORKSPACE_KEY]
      );
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to clear external calendar workspace cache');
    }
  }

  async clearAll(): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    const store = this.store;
    store.beginTransaction();
    try {
      await store.executeSql('DELETE FROM external_events');
      await store.executeSql('DELETE FROM external_cache_windows');
      await store.executeSql('DELETE FROM external_subscriptions');
      await store.executeSql('DELETE FROM external_cache_meta');
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to clear external calendar cache');
    }
  }
}
