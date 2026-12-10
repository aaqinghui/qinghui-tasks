// Outbox and local store for organizer entities (projects, tags, day plans, list templates and
// board columns), mirroring Android OrganizerStore.kt. A row carries mutation_id while it has
// unsent changes, flight_json while a write is in flight, and remote_json when the server rejected
// the version. applyRemote never overwrites a newer local version; settle/resolve are the only
// places that clear pending flags. projects/tags tables are projections of these rows.
import { relationalStore } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import {
  DayPlanData,
  OrganizerChange,
  OrganizerCommand,
  OrganizerEntity,
  OrganizerKind,
  OrganizerPending,
  ProjectOrganizerData,
  TagOrganizerData,
  validOrganizerChange,
  validOrganizerData
} from './OrganizerModels';

class OrganizerRow {
  kind: string = '';
  id: string = '';
  data: Object = new Object();
  version: number = 0;
  modifiedAt: number = 0;
  mutationId: string = '';
  flight: OrganizerCommand | undefined = undefined;
  remote: OrganizerChange | undefined = undefined;
  error: string = '';
}

function readRow(result: relationalStore.ResultSet): OrganizerRow {
  const row = new OrganizerRow();
  row.kind = result.getString(0);
  row.id = result.getString(1);
  row.data = JSON.parse(result.getString(2)) as Object;
  row.version = result.getLong(3);
  row.modifiedAt = result.getLong(4);
  row.mutationId = result.getString(5);
  const flight = result.getString(6);
  const remote = result.getString(7);
  row.flight = flight.length > 0 ? JSON.parse(flight) as OrganizerCommand : undefined;
  row.remote = remote.length > 0 ? JSON.parse(remote) as OrganizerChange : undefined;
  row.error = result.getString(8);
  return row;
}

const EMPTY_DAY_PLAN: DayPlanData = { items: [] };

const COLUMNS: string = 'kind, id, data_json, version, modified_at, mutation_id, flight_json, remote_json, error_text';

async function find(
  transaction: relationalStore.Transaction,
  kind: string,
  id: string
): Promise<OrganizerRow | undefined> {
  const result = await transaction.querySql(
    `SELECT ${COLUMNS} FROM organizer_entities WHERE kind = ? AND id = ?`, [kind, id]);
  try {
    return result.goToNextRow() ? readRow(result) : undefined;
  } finally {
    result.close();
  }
}

async function write(transaction: relationalStore.Transaction, row: OrganizerRow): Promise<void> {
  await transaction.execute(
    `INSERT INTO organizer_entities (${COLUMNS}) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(kind, id) DO UPDATE SET data_json = excluded.data_json, version = excluded.version,
     modified_at = excluded.modified_at, mutation_id = excluded.mutation_id, flight_json = excluded.flight_json,
     remote_json = excluded.remote_json, error_text = excluded.error_text`,
    [row.kind, row.id, JSON.stringify(row.data), row.version, row.modifiedAt, row.mutationId,
      row.flight === undefined ? '' : JSON.stringify(row.flight),
      row.remote === undefined ? '' : JSON.stringify(row.remote), row.error]);
}

async function writeMetadata(transaction: relationalStore.Transaction, row: OrganizerRow): Promise<void> {
  if (row.kind === OrganizerKind.project) {
    const data = row.data as ProjectOrganizerData;
    const name = row.id === 'inbox' ? '收集箱' : data.name;
    await transaction.execute(
      `INSERT INTO projects (id, name, updated_at) VALUES (?, ?, ?)
       ON CONFLICT(id) DO UPDATE SET name = excluded.name, updated_at = excluded.updated_at`,
      [row.id, name, row.modifiedAt]);
    if (data.archived !== undefined) {
      await transaction.execute('UPDATE projects SET archived = ? WHERE id = ?',
        [data.archived === true ? 1 : 0, row.id]);
    }
    if (typeof data.color === 'string' && /^#(?:[a-fA-F0-9]{6}|[a-fA-F0-9]{8})$/.test(data.color)) {
      await transaction.execute('UPDATE projects SET color = ?, color_custom = 1 WHERE id = ?',
        [data.color, row.id]);
    }
  } else if (row.kind === OrganizerKind.tag) {
    const data = row.data as TagOrganizerData;
    if (data.deleted === true) {
      await transaction.execute('DELETE FROM tags WHERE id = ?', [row.id]);
    } else {
      await transaction.execute(
        `INSERT INTO tags (id, project_id, name, color, updated_at) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET name = excluded.name, color = excluded.color, updated_at = excluded.updated_at`,
        [row.id, data.projectId, data.name, data.color ?? '', row.modifiedAt]);
    }
  }
}

function remoteRow(entity: OrganizerEntity): OrganizerRow {
  const row = new OrganizerRow();
  row.kind = entity.kind;
  row.id = entity.id;
  row.data = entity.data;
  row.version = entity.version;
  row.modifiedAt = entity.modifiedAt;
  return row;
}

export class OrganizerStore {
  static async create(transaction: relationalStore.Transaction): Promise<void> {
    await transaction.execute(
      `CREATE TABLE IF NOT EXISTS organizer_entities (
        kind TEXT NOT NULL, id TEXT NOT NULL, data_json TEXT NOT NULL,
        version INTEGER NOT NULL, modified_at INTEGER NOT NULL, mutation_id TEXT NOT NULL,
        flight_json TEXT NOT NULL, remote_json TEXT NOT NULL, error_text TEXT NOT NULL,
        PRIMARY KEY (kind, id))`);
    await transaction.execute(
      'CREATE TABLE IF NOT EXISTS organizer_cursor (id INTEGER PRIMARY KEY CHECK (id = 1), cursor INTEGER NOT NULL)');
  }

  static async queue(
    transaction: relationalStore.Transaction,
    kind: string,
    id: string,
    data: Object,
    expected: string | undefined = undefined,
    insertOnly: boolean = false
  ): Promise<boolean> {
    if (!validOrganizerData(kind, id, data)) {
      throw new Error('组织数据超出支持范围');
    }
    const existing = await find(transaction, kind, id);
    const row = existing ?? new OrganizerRow();
    if (insertOnly && existing !== undefined) {
      return false;
    }
    if (expected !== undefined && expected !== JSON.stringify(existing?.data ?? (kind === OrganizerKind.dayPlan ? EMPTY_DAY_PLAN : row.data))) {
      throw new Error('计划已有其他改动，请重新打开后保存');
    }
    if (existing !== undefined && JSON.stringify(row.data) === JSON.stringify(data)) {
      return false;
    }
    // expectedData implements optimistic concurrency for whole-document editors (day plan): the
    // save fails if another screen changed the row since it was read.
    row.kind = kind;
    row.id = id;
    row.data = data;
    row.modifiedAt = Date.now();
    row.mutationId = util.generateRandomUUID();
    row.error = '';
    await write(transaction, row);
    await writeMetadata(transaction, row);
    return true;
  }

  static async seedBoardMetadata(transaction: relationalStore.Transaction, id: string, data: Object): Promise<void> {
    if (!validOrganizerData(OrganizerKind.boardColumns, id, data)) {
      return;
    }
    const current = await find(transaction, OrganizerKind.boardColumns, id);
    // A seed is only a placeholder: never overwrite a row that already has a version or an unsent
    // mutation.
    if (current !== undefined && (current.version > 0 || current.mutationId.length > 0)) {
      return;
    }
    const row = current ?? new OrganizerRow();
    row.kind = OrganizerKind.boardColumns;
    row.id = id;
    row.data = data;
    await write(transaction, row);
  }

  static async readData(transaction: relationalStore.Transaction, kind: string, id: string): Promise<Object | undefined> {
    return (await find(transaction, kind, id))?.data;
  }

  static async read(store: relationalStore.RdbStore, kind: string, id: string = '', from: string = '',
    to: string = ''): Promise<OrganizerEntity[]> {
    const result = await store.querySql(
      `SELECT ${COLUMNS} FROM organizer_entities WHERE kind = ? AND (? = '' OR id = ?)
       AND (? = '' OR id >= ?) AND (? = '' OR id <= ?)
       ORDER BY modified_at DESC, id ASC`, [kind, id, id, from, from, to, to]);
    const entities: OrganizerEntity[] = [];
    try {
      while (result.goToNextRow()) {
        const row = readRow(result);
        entities.push({ kind: row.kind, id: row.id, data: row.data, version: row.version, modifiedAt: row.modifiedAt });
      }
    } finally {
      result.close();
    }
    return entities;
  }

  static async pending(store: relationalStore.RdbStore): Promise<OrganizerPending[]> {
    const result = await store.querySql(
      `SELECT ${COLUMNS} FROM organizer_entities WHERE mutation_id <> '' ORDER BY modified_at ASC, id ASC`);
    const pending: OrganizerPending[] = [];
    try {
      while (result.goToNextRow()) {
        const row = readRow(result);
        pending.push(new OrganizerPending(row.kind, row.id, row.data, row.version, row.remote, row.error));
      }
    } finally {
      result.close();
    }
    return pending;
  }

  static async cursor(store: relationalStore.RdbStore): Promise<number> {
    const result = await store.querySql('SELECT cursor FROM organizer_cursor WHERE id = 1');
    try {
      return result.goToNextRow() ? result.getLong(0) : 0;
    } finally {
      result.close();
    }
  }

  static async advance(transaction: relationalStore.Transaction, cursor: number): Promise<void> {
    await transaction.execute(
      `INSERT INTO organizer_cursor (id, cursor) VALUES (1, ?)
       ON CONFLICT(id) DO UPDATE SET cursor = MAX(cursor, excluded.cursor)`, [cursor]);
  }

  static async applyRemote(transaction: relationalStore.Transaction, change: OrganizerChange): Promise<boolean> {
    if (!validOrganizerChange(change)) {
      throw new Error('服务器返回了无效的组织变更');
    }
    const entity = change.entity;
    const row = await find(transaction, entity.kind, entity.id);
    if (row !== undefined && (entity.version <= row.version ||
      (row.remote !== undefined && entity.version <= row.remote.entity.version))) {
      return false;
    }
    const adoptRemoteBoard = entity.kind === OrganizerKind.boardColumns && row?.version === 0 && row.flight === undefined;
    // A board-column seed (version 0, never pushed) adopts remote columns directly; a locally
    // edited row keeps its mutation and records the remote change for explicit resolution.
    if (row !== undefined && row.mutationId.length > 0 && !adoptRemoteBoard) {
      row.remote = change;
      await write(transaction, row);
    } else {
      const next = remoteRow(entity);
      await write(transaction, next);
      await writeMetadata(transaction, next);
    }
    return true;
  }

  static async hasPending(transaction: relationalStore.Transaction, kind: string, id: string): Promise<boolean> {
    const row = await find(transaction, kind, id);
    return row !== undefined && row.mutationId.length > 0;
  }

  static async prepare(
    transaction: relationalStore.Transaction,
    kind: string,
    id: string
  ): Promise<OrganizerCommand | undefined> {
    const row = await find(transaction, kind, id);
    if (row === undefined || row.mutationId.length === 0 || row.error.length > 0) {
      return undefined;
    }
    if (row.flight !== undefined) {
      return row.flight;
    }
    if (row.remote !== undefined) {
      return undefined;
    }
    const command: OrganizerCommand = {
      kind: row.kind, id: row.id, mutationId: row.mutationId, baseVersion: row.version,
      updatedAt: row.modifiedAt, data: row.data
    };
    row.flight = command;
    await write(transaction, row);
    return command;
  }

  static async settle(
    transaction: relationalStore.Transaction,
    command: OrganizerCommand,
    change: OrganizerChange | undefined,
    conflict: boolean,
    error: string
  ): Promise<void> {
    const row = await find(transaction, command.kind, command.id);
    // Clear the flight marker only when it belongs to this command: a newer mutation or a late
    // response for an older command must not clear it.
    if (row === undefined || row.flight?.mutationId !== command.mutationId) {
      return;
    }
    row.flight = undefined;
    if (change === undefined) {
      row.error = error;
    } else if (conflict) {
      if (row.remote === undefined || change.entity.version >= row.remote.entity.version) {
        row.remote = change;
      }
    } else {
      const newest = row.remote !== undefined && row.remote.entity.version > change.entity.version
        ? row.remote : change;
      if (row.mutationId === command.mutationId) {
        const next = remoteRow(newest.entity);
        await write(transaction, next);
        await writeMetadata(transaction, next);
        return;
      }
      row.version = change.entity.version;
      row.remote = newest === change ? undefined : newest;
    }
    await write(transaction, row);
  }

  static async resolve(
    transaction: relationalStore.Transaction,
    kind: string,
    id: string,
    keepLocal: boolean
  ): Promise<void> {
    const row = await find(transaction, kind, id);
    if (row === undefined) {
      return;
    }
    if (row.flight !== undefined) {
      throw new Error('正在确认先前写入，请先重试同步');
    }
    if (row.remote !== undefined && !keepLocal) {
      const next = remoteRow(row.remote.entity);
      await write(transaction, next);
      await writeMetadata(transaction, next);
      return;
    }
    if (row.remote !== undefined) {
      row.version = row.remote.entity.version;
      row.remote = undefined;
      // Keeping local re-arms the row with a fresh mutation id at the remote version, so the next
      // push is a new compare-and-set rather than a replay.
      row.mutationId = util.generateRandomUUID();
      row.modifiedAt = Date.now();
    }
    row.error = '';
    await write(transaction, row);
  }
}
