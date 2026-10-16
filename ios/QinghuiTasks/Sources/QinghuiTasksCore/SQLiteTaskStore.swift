import Foundation
import CSQLite

public enum SQLiteTaskStoreError: Error, LocalizedError {
    case open(String)
    case statement(String)
    case encoding

    public var errorDescription: String? {
        switch self {
        case .open(let message): "SQLite 打开失败：\(message)"
        case .statement(let message): "SQLite 操作失败：\(message)"
        case .encoding: "任务编码失败"
        }
    }
}

public final class SQLiteTaskStore {
    private var database: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(url.path, &database) == SQLITE_OK else {
            let message = database.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let database { sqlite3_close(database) }
            throw SQLiteTaskStoreError.open(message)
        }
        try execute("""
        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL,
            due_date TEXT NOT NULL DEFAULT '',
            completed INTEGER NOT NULL DEFAULT 0,
            deleted INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL,
            payload_json TEXT NOT NULL
        )
        """)
        try execute("CREATE INDEX IF NOT EXISTS tasks_due_date_idx ON tasks(due_date)")
        try execute("CREATE TABLE IF NOT EXISTS metadata (key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL)")
    }

    deinit {
        if let database { sqlite3_close(database) }
    }

    public static func defaultURL() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appendingPathComponent("QinghuiTasks/qinghui_tasks.db")
    }

    public func tasks(includeDeleted: Bool = false) throws -> [QinghuiTask] {
        let sql = includeDeleted
            ? "SELECT payload_json FROM tasks ORDER BY completed ASC, due_date ASC, updated_at DESC"
            : "SELECT payload_json FROM tasks WHERE deleted = 0 ORDER BY completed ASC, due_date ASC, updated_at DESC"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { throw storeError() }
        defer { sqlite3_finalize(statement) }
        var result: [QinghuiTask] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let raw = sqlite3_column_text(statement, 0) else { continue }
            let data = Data(String(cString: raw).utf8)
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            result.append(try QinghuiTask(backupObject: object))
        }
        return result
    }

    public func save(_ task: QinghuiTask) throws {
        let payload = try JSONSerialization.data(withJSONObject: task.backupObject(), options: [.sortedKeys])
        guard let json = String(data: payload, encoding: .utf8) else { throw SQLiteTaskStoreError.encoding }
        let sql = "INSERT OR REPLACE INTO tasks (id,title,due_date,completed,deleted,updated_at,payload_json) VALUES (?,?,?,?,?,?,?)"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { throw storeError() }
        defer { sqlite3_finalize(statement) }
        bind(task.id, at: 1, to: statement)
        bind(task.title, at: 2, to: statement)
        bind(task.dueDate, at: 3, to: statement)
        sqlite3_bind_int(statement, 4, task.completed ? 1 : 0)
        sqlite3_bind_int(statement, 5, task.deleted ? 1 : 0)
        sqlite3_bind_int64(statement, 6, sqlite3_int64(task.updatedAt))
        bind(json, at: 7, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw storeError() }
    }

    public func saveAll(_ tasks: [QinghuiTask]) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try execute("DELETE FROM tasks")
            for task in tasks { try save(task) }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    public func loadBackup() throws -> QinghuiBackup {
        let categories: [TaskCategory] = try loadMetadata([TaskCategory].self, key: "categories") ?? TaskCategory.defaults
        let projects: [TaskProject] = try loadMetadata([TaskProject].self, key: "projects") ?? [.inbox]
        let statuses: [TaskKanbanStatus] = try loadMetadata([TaskKanbanStatus].self, key: "kanbanStatuses") ?? TaskKanbanStatus.defaults
        let folders: [ProjectFolder] = try loadMetadata([ProjectFolder].self, key: "projectFolders") ?? []
        return QinghuiBackup(tasks: try tasks(includeDeleted: true), categories: categories, projects: projects, kanbanStatuses: statuses, projectFolders: folders)
    }

    public func saveBackup(_ backup: QinghuiBackup) throws {
        try saveAll(backup.tasks)
        try saveMetadata(backup.categories, key: "categories")
        try saveMetadata(backup.projects, key: "projects")
        try saveMetadata(backup.kanbanStatuses, key: "kanbanStatuses")
        try saveMetadata(backup.projectFolders, key: "projectFolders")
    }

    public func saveMetadata<T: Encodable>(_ value: T, key: String) throws {
        let data = try encoder.encode(value)
        guard let json = String(data: data, encoding: .utf8) else { throw SQLiteTaskStoreError.encoding }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "INSERT OR REPLACE INTO metadata(key,value_json) VALUES(?,?)", -1, &statement, nil) == SQLITE_OK else { throw storeError() }
        defer { sqlite3_finalize(statement) }
        bind(key, at: 1, to: statement)
        bind(json, at: 2, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw storeError() }
    }

    public func loadMetadata<T: Decodable>(_ type: T.Type, key: String) throws -> T? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT value_json FROM metadata WHERE key=?", -1, &statement, nil) == SQLITE_OK else { throw storeError() }
        defer { sqlite3_finalize(statement) }
        bind(key, at: 1, to: statement)
        guard sqlite3_step(statement) == SQLITE_ROW, let raw = sqlite3_column_text(statement, 0) else { return nil }
        return try decoder.decode(type, from: Data(String(cString: raw).utf8))
    }

    public func saveSyncState(lastSyncAt: Int64, status: String) throws {
        try saveMetadata(lastSyncAt, key: "lastSyncAt")
        try saveMetadata(status, key: "lastSyncStatus")
    }

    private func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(database, sql, nil, nil, &errorMessage) == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? storeError().localizedDescription
            sqlite3_free(errorMessage)
            throw SQLiteTaskStoreError.statement(message)
        }
    }

    private func bind(_ value: String, at index: Int32, to statement: OpaquePointer?) {
        sqlite3_bind_text(statement, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }

    private func storeError() -> SQLiteTaskStoreError {
        SQLiteTaskStoreError.statement(database.map { String(cString: sqlite3_errmsg($0)) } ?? "database closed")
    }
}
