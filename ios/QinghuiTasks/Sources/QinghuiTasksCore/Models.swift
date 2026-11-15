import Foundation

public struct ChecklistItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var completed: Bool

    public init(id: String = UUID().uuidString, title: String, completed: Bool = false) {
        self.id = id
        self.title = title
        self.completed = completed
    }
}

public struct QinghuiTask: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var note: String
    public var checklistItemsJson: String
    public var tagIdsJson: String
    public var dueDate: String
    public var dueTime: String
    public var endDate: String
    public var endTime: String
    public var url: String
    public var reminderTimesJson: String
    public var repeatJson: String
    public var priority: String
    public var kanbanStatus: String
    public var categoryId: String
    public var projectId: String
    public var parentId: String?
    public var completed: Bool
    public var pinned: Bool
    public var createdAt: String
    public var updatedAt: Int64
    public var dirty: Bool
    public var deleted: Bool
    public var conflictRemoteJson: String
    public var conflictRemoteDeleted: Bool
    public var remoteJson: String
    public var baselineJson: String
    public var repeatSeriesId: String?
    public var repeatInstanceDate: String?

    public init(
        id: String = QinghuiTask.newID(),
        title: String,
        note: String = "",
        checklistItemsJson: String = "",
        tagIdsJson: String = "",
        dueDate: String = "",
        dueTime: String = "",
        endDate: String = "",
        endTime: String = "",
        url: String = "",
        reminderTimesJson: String = "",
        repeatJson: String = "",
        priority: String = "none",
        kanbanStatus: String = "",
        categoryId: String = "life",
        projectId: String = "inbox",
        parentId: String? = nil,
        completed: Bool = false,
        pinned: Bool = false,
        createdAt: String = ISO8601DateFormatter().string(from: Date()),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        dirty: Bool = true,
        deleted: Bool = false,
        conflictRemoteJson: String = "",
        conflictRemoteDeleted: Bool = false,
        remoteJson: String = "",
        baselineJson: String = "",
        repeatSeriesId: String? = nil,
        repeatInstanceDate: String? = nil
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.checklistItemsJson = checklistItemsJson
        self.tagIdsJson = tagIdsJson
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.endDate = endDate
        self.endTime = endTime
        self.url = url
        self.reminderTimesJson = reminderTimesJson
        self.repeatJson = repeatJson
        self.priority = priority
        self.kanbanStatus = kanbanStatus
        self.categoryId = categoryId
        self.projectId = projectId
        self.parentId = parentId
        self.completed = completed
        self.pinned = pinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.dirty = dirty
        self.deleted = deleted
        self.conflictRemoteJson = conflictRemoteJson
        self.conflictRemoteDeleted = conflictRemoteDeleted
        self.remoteJson = remoteJson
        self.baselineJson = baselineJson
        self.repeatSeriesId = repeatSeriesId
        self.repeatInstanceDate = repeatInstanceDate
    }

    public var checklistItems: [ChecklistItem] {
        get { Self.decodeChecklist(checklistItemsJson) }
        set {
            let values = newValue.map { ["id": $0.id, "title": $0.title, "completed": $0.completed] as [String: Any] }
            if let data = try? JSONSerialization.data(withJSONObject: values) { checklistItemsJson = String(decoding: data, as: UTF8.self) }
        }
    }

    public var tagIds: [String] {
        get { Self.decodeStringArray(tagIdsJson) }
        set { tagIdsJson = Self.encodeJSON(newValue) }
    }

    public var hasSyncConflict: Bool { conflictRemoteDeleted || !conflictRemoteJson.isEmpty }

    public static func newID() -> String {
        "reminder_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(7).lowercased())"
    }

    public func backupObject() -> [String: Any] {
        [
            "id": id, "title": title, "note": note,
            "checklistItemsJson": checklistItemsJson, "tagIdsJson": tagIdsJson,
            "dueDate": dueDate, "dueTime": dueTime, "endDate": endDate, "endTime": endTime,
            "url": url, "reminderTimesJson": reminderTimesJson, "repeatJson": repeatJson,
            "priority": priority, "kanbanStatus": kanbanStatus,
            "categoryId": categoryId, "projectId": projectId, "parentId": parentId as Any? ?? NSNull(),
            "completed": completed, "pinned": pinned, "createdAt": createdAt, "updatedAt": updatedAt,
            "dirty": dirty, "deleted": deleted,
            "conflictRemoteJson": conflictRemoteJson, "conflictRemoteDeleted": conflictRemoteDeleted,
            "remoteJson": remoteJson, "baselineJson": baselineJson,
        ]
    }

    public init(backupObject object: [String: Any]) throws {
        guard let id = object["id"] as? String, !id.isEmpty,
              let title = object["title"] as? String, !title.isEmpty else {
            throw BackupError.invalidTask
        }
        let remote = Self.decodeObject(object["remoteJson"] as? String ?? "")
        let baseline = Self.decodeObject(object["baselineJson"] as? String ?? "")
        func legacyArray(_ backupKey: String, siYuanKey: String) -> String {
            if let direct = object[backupKey] as? String { return direct }
            if let array = remote[siYuanKey] ?? baseline[siYuanKey], JSONSerialization.isValidJSONObject(array),
               let data = try? JSONSerialization.data(withJSONObject: array) { return String(decoding: data, as: UTF8.self) }
            return ""
        }
        self.init(
            id: id,
            title: title,
            note: object["note"] as? String ?? "",
            checklistItemsJson: legacyArray("checklistItemsJson", siYuanKey: "checklistItems"),
            tagIdsJson: legacyArray("tagIdsJson", siYuanKey: "tagIds"),
            dueDate: object["dueDate"] as? String ?? "",
            dueTime: object["dueTime"] as? String ?? "",
            endDate: object["endDate"] as? String ?? remote["endDate"] as? String ?? baseline["endDate"] as? String ?? "",
            endTime: object["endTime"] as? String ?? remote["endTime"] as? String ?? baseline["endTime"] as? String ?? "",
            url: object["url"] as? String ?? remote["url"] as? String ?? baseline["url"] as? String ?? "",
            reminderTimesJson: object["reminderTimesJson"] as? String ?? "",
            repeatJson: object["repeatJson"] as? String ?? "",
            priority: object["priority"] as? String ?? "none",
            kanbanStatus: object["kanbanStatus"] as? String ?? remote["kanbanStatus"] as? String ?? baseline["kanbanStatus"] as? String ?? "",
            categoryId: object["categoryId"] as? String ?? "life",
            projectId: object["projectId"] as? String ?? "inbox",
            parentId: object["parentId"] as? String,
            completed: object["completed"] as? Bool ?? false,
            pinned: object["pinned"] as? Bool ?? false,
            createdAt: object["createdAt"] as? String ?? ISO8601DateFormatter().string(from: Date()),
            updatedAt: (object["updatedAt"] as? NSNumber)?.int64Value ?? 0,
            dirty: object["dirty"] as? Bool ?? true,
            deleted: object["deleted"] as? Bool ?? false,
            conflictRemoteJson: object["conflictRemoteJson"] as? String ?? "",
            conflictRemoteDeleted: object["conflictRemoteDeleted"] as? Bool ?? false,
            remoteJson: object["remoteJson"] as? String ?? "",
            baselineJson: object["baselineJson"] as? String ?? ""
        )
    }

    public func siYuanObject() -> [String: Any] {
        var object = Self.decodeObject(remoteJson)
        object["id"] = id
        object["title"] = title.trimmingCharacters(in: .whitespacesAndNewlines)
        object["date"] = dueDate
        object["completed"] = completed
        if pinned { object["pinned"] = true } else { object.removeValue(forKey: "pinned") }
        object["createdAt"] = createdAt
        object["priority"] = priority
        object["categoryId"] = categoryId
        object["projectId"] = projectId.isEmpty ? "inbox" : projectId
        if let parentId, !parentId.isEmpty { object["parentId"] = parentId } else { object.removeValue(forKey: "parentId") }
        putOrRemove("note", note, in: &object)
        putOrRemove("time", dueTime, in: &object)
        putOrRemove("endDate", endDate, in: &object)
        putOrRemove("endTime", endTime, in: &object)
        putOrRemove("url", url, in: &object)
        putOrRemove("kanbanStatus", kanbanStatus, in: &object)
        let reminders = Self.decodeAnyArray(reminderTimesJson)
        if reminders.isEmpty { object.removeValue(forKey: "reminderTimes") } else { object["reminderTimes"] = reminders }
        let items = Self.decodeChecklist(checklistItemsJson)
        if items.isEmpty { object.removeValue(forKey: "checklistItems") }
        else { object["checklistItems"] = items.map { ["id": $0.id, "title": $0.title, "completed": $0.completed] } }
        let tags = Self.decodeStringArray(tagIdsJson)
        if tags.isEmpty { object.removeValue(forKey: "tagIds") } else { object["tagIds"] = tags }
        if !repeatJson.isEmpty, let data = repeatJson.data(using: .utf8), let repeatObject = try? JSONSerialization.jsonObject(with: data) {
            object["repeat"] = repeatObject
        } else { object.removeValue(forKey: "repeat") }
        if completed { object["completedTime"] = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(updatedAt) / 1000)) }
        else { object.removeValue(forKey: "completedTime") }
        return object
    }

    public static func fromSiYuan(id: String, object: [String: Any]) throws -> QinghuiTask {
        let remoteData = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let remote = String(decoding: remoteData, as: UTF8.self)
        let reminders = object["reminderTimes"]
        let repeatObject = object["repeat"]
        let checklistItems = object["checklistItems"]
        let tagIds = object["tagIds"]
        return QinghuiTask(
            id: object["id"] as? String ?? id,
            title: object["title"] as? String ?? "未命名任务",
            note: object["note"] as? String ?? "",
            checklistItemsJson: Self.jsonString(checklistItems),
            tagIdsJson: Self.jsonString(tagIds),
            dueDate: object["date"] as? String ?? "",
            dueTime: object["time"] as? String ?? "",
            endDate: object["endDate"] as? String ?? "",
            endTime: object["endTime"] as? String ?? "",
            url: object["url"] as? String ?? "",
            reminderTimesJson: Self.jsonString(reminders),
            repeatJson: Self.jsonString(repeatObject),
            priority: object["priority"] as? String ?? "none",
            kanbanStatus: object["kanbanStatus"] as? String ?? "",
            categoryId: object["categoryId"] as? String ?? "life",
            projectId: object["projectId"] as? String ?? "inbox",
            parentId: object["parentId"] as? String,
            completed: object["completed"] as? Bool ?? false,
            pinned: object["pinned"] as? Bool ?? false,
            createdAt: object["createdAt"] as? String ?? ISO8601DateFormatter().string(from: Date()),
            updatedAt: 0,
            dirty: false,
            remoteJson: remote,
            baselineJson: remote
        )
    }

    public static func decodeChecklist(_ raw: String) -> [ChecklistItem] {
        guard let data = raw.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return values.compactMap { value in
            guard let title = value["title"] as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return ChecklistItem(id: value["id"] as? String ?? UUID().uuidString, title: title, completed: value["completed"] as? Bool ?? false)
        }
    }

    public static func decodeStringArray(_ raw: String) -> [String] {
        guard let data = raw.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return values
    }

    public static func decodeAnyArray(_ raw: String) -> [Any] {
        guard let data = raw.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return values
    }

    public static func encodeJSON<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func decodeObject(_ raw: String) -> [String: Any] {
        guard let data = raw.data(using: .utf8), let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return value
    }

    public static func jsonString(_ value: Any?) -> String {
        guard let value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private func putOrRemove(_ key: String, _ value: String, in object: inout [String: Any]) {
        if value.isEmpty { object.removeValue(forKey: key) } else { object[key] = value }
    }
}

public struct TaskCategory: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    public var icon: String
    public var updatedAt: Int64
    public var deletedAt: Int64?

    public init(id: String, name: String, color: String, icon: String = "", updatedAt: Int64 = 0, deletedAt: Int64? = nil) {
        self.id = id; self.name = name; self.color = color; self.icon = icon; self.updatedAt = updatedAt; self.deletedAt = deletedAt
    }

    public static let defaults = [
        TaskCategory(id: "work", name: "工作", color: "#E74C3C", icon: "🎯"),
        TaskCategory(id: "study", name: "学习", color: "#3498DB", icon: "📖"),
        TaskCategory(id: "life", name: "生活", color: "#27AE60", icon: "☘️"),
    ]
}

public struct ProjectTag: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    public init(id: String = UUID().uuidString, name: String, color: String = "#5479D4") { self.id = id; self.name = name; self.color = color }
}

public struct TaskProject: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    public var sort: Int
    public var folderId: String
    public var tags: [ProjectTag]
    public var modifiedAt: Int64
    public var archived: Bool
    public init(id: String, name: String, color: String = "#5479D4", sort: Int = 0, folderId: String = "", tags: [ProjectTag] = [], modifiedAt: Int64 = 0, archived: Bool = false) {
        self.id = id; self.name = name; self.color = color; self.sort = sort; self.folderId = folderId; self.tags = tags; self.modifiedAt = modifiedAt; self.archived = archived
    }
    public static let inbox = TaskProject(id: "inbox", name: "收件箱", sort: Int.min)
}

public struct ProjectFolder: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var sort: Int
    public var parentId: String
    public var icon: String
    public var collapsed: Bool
    public init(id: String, name: String, sort: Int = 0, parentId: String = "", icon: String = "📂", collapsed: Bool = false) {
        self.id = id; self.name = name; self.sort = sort; self.parentId = parentId; self.icon = icon; self.collapsed = collapsed
    }
}

public struct TaskKanbanStatus: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: String
    public var icon: String
    public var isFixed: Bool
    public var sort: Int
    public var projectId: String
    public init(id: String, name: String, color: String = "#5479D4", icon: String = "", isFixed: Bool = false, sort: Int = 0, projectId: String = "") {
        self.id = id; self.name = name; self.color = color; self.icon = icon; self.isFixed = isFixed; self.sort = sort; self.projectId = projectId
    }
    public static let defaults = [
        TaskKanbanStatus(id: "doing", name: "进行中", isFixed: true),
        TaskKanbanStatus(id: "completed", name: "已完成", color: "#61B69E", isFixed: true, sort: 10),
        TaskKanbanStatus(id: "abandoned", name: "放弃", color: "#8A93A5", isFixed: true, sort: 20),
    ]
}

public struct QinghuiBackup: Sendable {
    public var exportedAt: String
    public var tasks: [QinghuiTask]
    public var categories: [TaskCategory]
    public var projects: [TaskProject]
    public var kanbanStatuses: [TaskKanbanStatus]
    public var projectFolders: [ProjectFolder]
    public var taskFiltersJson: String

    public init(exportedAt: String = ISO8601DateFormatter().string(from: Date()), tasks: [QinghuiTask], categories: [TaskCategory], projects: [TaskProject], kanbanStatuses: [TaskKanbanStatus] = TaskKanbanStatus.defaults, projectFolders: [ProjectFolder] = [], taskFiltersJson: String = "") {
        self.exportedAt = exportedAt; self.tasks = tasks; self.categories = categories; self.projects = projects; self.kanbanStatuses = kanbanStatuses; self.projectFolders = projectFolders; self.taskFiltersJson = taskFiltersJson
    }

    public func encoded() throws -> Data {
        let taskFilters = (try? JSONSerialization.jsonObject(with: Data(taskFiltersJson.utf8))) as? [Any] ?? []
        let root: [String: Any] = [
            "format": "qinghui.tasks.backup", "version": 1, "exportedAt": exportedAt,
            "tasks": tasks.map { $0.backupObject() },
            "categories": categories.map { ["id": $0.id, "name": $0.name, "color": $0.color, "icon": $0.icon, "updatedAt": $0.updatedAt, "deletedAt": $0.deletedAt as Any? ?? NSNull()] as [String: Any] },
            "projects": projects.map { ["id": $0.id, "name": $0.name, "color": $0.color, "sort": $0.sort, "folderId": $0.folderId, "tags": $0.tags.map { ["id": $0.id, "name": $0.name, "color": $0.color] as [String: Any] }, "modifiedAt": $0.modifiedAt, "archived": $0.archived] as [String: Any] },
            "kanbanStatuses": kanbanStatuses.map { ["id": $0.id, "name": $0.name, "color": $0.color, "icon": $0.icon, "isFixed": $0.isFixed, "sort": $0.sort, "projectId": $0.projectId] as [String: Any] },
            "projectFolders": projectFolders.map { ["id": $0.id, "name": $0.name, "sort": $0.sort, "parentId": $0.parentId, "icon": $0.icon, "collapsed": $0.collapsed] as [String: Any] },
            "taskFilters": taskFilters,
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    public static func decode(_ data: Data) throws -> QinghuiBackup {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["format"] as? String == "qinghui.tasks.backup", (root["version"] as? Int) == 1 else {
            throw BackupError.invalidFormat
        }
        let tasks = try (root["tasks"] as? [[String: Any]] ?? []).map(QinghuiTask.init(backupObject:))
        let categories = (root["categories"] as? [[String: Any]] ?? []).compactMap { raw -> TaskCategory? in
            guard let id = raw["id"] as? String else { return nil }
            return TaskCategory(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#27AE60", icon: raw["icon"] as? String ?? "", updatedAt: (raw["updatedAt"] as? NSNumber)?.int64Value ?? 0, deletedAt: (raw["deletedAt"] as? NSNumber)?.int64Value)
        }
        let projects = (root["projects"] as? [[String: Any]] ?? []).compactMap { raw -> TaskProject? in
            guard let id = raw["id"] as? String else { return nil }
            let tags = (raw["tags"] as? [[String: Any]] ?? []).compactMap { tag -> ProjectTag? in
                guard let tagId = tag["id"] as? String else { return nil }
                return ProjectTag(id: tagId, name: tag["name"] as? String ?? tagId, color: tag["color"] as? String ?? "#5479D4")
            }
            return TaskProject(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#5479D4", sort: raw["sort"] as? Int ?? 0, folderId: raw["folderId"] as? String ?? "", tags: tags, modifiedAt: (raw["modifiedAt"] as? NSNumber)?.int64Value ?? 0, archived: raw["archived"] as? Bool ?? false)
        }
        let statuses = (root["kanbanStatuses"] as? [[String: Any]] ?? []).compactMap { raw -> TaskKanbanStatus? in
            guard let id = raw["id"] as? String else { return nil }
            return TaskKanbanStatus(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#5479D4", icon: raw["icon"] as? String ?? "", isFixed: raw["isFixed"] as? Bool ?? false, sort: raw["sort"] as? Int ?? 0, projectId: raw["projectId"] as? String ?? "")
        }
        let folders = (root["projectFolders"] as? [[String: Any]] ?? []).compactMap { raw -> ProjectFolder? in
            guard let id = raw["id"] as? String else { return nil }
            return ProjectFolder(id: id, name: raw["name"] as? String ?? id, sort: raw["sort"] as? Int ?? 0, parentId: raw["parentId"] as? String ?? "", icon: raw["icon"] as? String ?? "📂", collapsed: raw["collapsed"] as? Bool ?? false)
        }
        let taskFiltersJson: String = {
            guard let filters = root["taskFilters"],
                  let data = try? JSONSerialization.data(withJSONObject: filters, options: [.sortedKeys]) else {
                return ""
            }
            return String(decoding: data, as: UTF8.self)
        }()
        return QinghuiBackup(exportedAt: root["exportedAt"] as? String ?? "", tasks: tasks, categories: categories, projects: projects, kanbanStatuses: statuses.isEmpty ? TaskKanbanStatus.defaults : statuses, projectFolders: folders, taskFiltersJson: taskFiltersJson)
    }
}

public enum BackupError: Error, Sendable { case invalidFormat, invalidTask }
