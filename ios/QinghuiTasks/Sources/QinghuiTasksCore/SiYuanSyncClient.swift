import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct SiYuanConnectionConfig: Sendable, Equatable {
    public var baseURL: URL
    public var token: String
    public init(baseURL: URL, token: String) { self.baseURL = baseURL; self.token = token }
}

public enum SiYuanSyncError: Error, LocalizedError {
    case invalidConfiguration
    case http(Int, String)
    case missingReminderFile
    case conflict(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration: "思源地址或 Token 无效"
        case .http(let code, let message): "思源 HTTP \(code)：\(message)"
        case .missingReminderFile: "思源 reminder.json 不存在，但本地有同步基线；为保护数据已停止同步"
        case .conflict(let title): "同步冲突：任务“\(title)”两端同时修改，请先处理冲突"
        }
    }
}

public struct SiYuanSyncClient: Sendable {
    private let configuration: SiYuanConnectionConfig
    private let session: URLSession
    private let root = "/data/storage/petal/siyuan-plugin-task-note-management/"

    public init(configuration: SiYuanConnectionConfig, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func testConnection() async throws -> String {
        let file = try await getFile(root + "reminder.json")
        if file.missing { return "思源已连接，reminder.json 尚不存在" }
        let tasks = try JSONSerialization.jsonObject(with: file.data) as? [String: Any] ?? [:]
        return "思源已连接：读取任务 \(tasks.count) 条"
    }

    public func sync(local: QinghuiBackup) async throws -> QinghuiBackup {
        guard configuration.baseURL.scheme == "https" || configuration.baseURL.scheme == "http",
              !configuration.token.isEmpty else { throw SiYuanSyncError.invalidConfiguration }

        let categories = try await syncCategories(local.categories)
        let projects = try await syncProjects(local.projects)
        let projectFolders = try await readProjectFolders(fallback: local.projectFolders)
        let statuses = try await readStatuses(projects: projects, fallback: local.kanbanStatuses)

        let initial = try await getFile(root + "reminder.json")
        let remoteTasks = initial.missing ? [String: Any]() : (try JSONSerialization.jsonObject(with: initial.data) as? [String: Any] ?? [:])
        if initial.missing && local.tasks.contains(where: { !$0.baselineJson.isEmpty }) { throw SiYuanSyncError.missingReminderFile }
        let localById = Dictionary(uniqueKeysWithValues: local.tasks.map { ($0.id, $0) })
        var final = [String: QinghuiTask]()
        var toPush = [QinghuiTask]()
        var toDelete = Set<String>()

        let deletedCategories = Set(categories.filter { $0.deletedAt != nil }.map(\.id))
        for (id, raw) in remoteTasks {
            guard let object = raw as? [String: Any] else { continue }
            let remoteTask = try QinghuiTask.fromSiYuan(id: id, object: object)
            let localTask = localById[id]
            if localTask == nil {
                var imported = remoteTask
                if deletedCategories.contains(imported.categoryId) {
                    imported.categoryId = "life"
                    imported.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
                    imported.dirty = true
                    toPush.append(imported)
                }
                final[id] = imported
                continue
            }
            guard let localTask else { continue }
            if localTask.deleted {
                if localTask.baselineJson.isEmpty || Self.canonical(object) != Self.canonical(QinghuiTask.decodeObject(localTask.baselineJson)) {
                    throw SiYuanSyncError.conflict(localTask.title)
                }
                toDelete.insert(id)
                continue
            }
            if !localTask.dirty {
                final[id] = remoteTask
                continue
            }
            if !localTask.baselineJson.isEmpty && Self.canonical(object) == Self.canonical(QinghuiTask.decodeObject(localTask.baselineJson)) {
                final[id] = localTask
                toPush.append(localTask)
            } else if Self.canonical(object) == Self.canonical(localTask.siYuanObject()) {
                final[id] = localTask
            } else {
                throw SiYuanSyncError.conflict(localTask.title)
            }
        }

        for task in local.tasks where remoteTasks[task.id] == nil {
            if task.deleted {
                continue
            } else if task.dirty && task.baselineJson.isEmpty {
                final[task.id] = task
                toPush.append(task)
            } else if task.dirty {
                throw SiYuanSyncError.conflict(task.title)
            }
        }

        if !toPush.isEmpty || !toDelete.isEmpty {
            let latest = try await getFile(root + "reminder.json")
            if latest.missing && !initial.missing { throw SiYuanSyncError.missingReminderFile }
            var latestTasks = latest.missing ? [String: Any]() : (try JSONSerialization.jsonObject(with: latest.data) as? [String: Any] ?? [:])
            for task in toPush {
                let original = remoteTasks[task.id] as? [String: Any]
                let current = latestTasks[task.id] as? [String: Any]
                if Self.canonical(original) != Self.canonical(current) { throw SiYuanSyncError.conflict(task.title) }
                latestTasks[task.id] = task.siYuanObject()
            }
            for id in toDelete {
                let original = remoteTasks[id] as? [String: Any]
                let current = latestTasks[id] as? [String: Any]
                if Self.canonical(original) != Self.canonical(current) { throw SiYuanSyncError.conflict(localById[id]?.title ?? id) }
                latestTasks.removeValue(forKey: id)
            }
            if !initial.missing { try await putFile(root + "reminder.json", filename: "reminder.json", json: latestTasks) }
            else if !latestTasks.isEmpty { try await putFile(root + "reminder.json", filename: "reminder.json", json: latestTasks) }
        }

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var resultTasks = Array(final.values)
        for index in resultTasks.indices where toPush.contains(where: { $0.id == resultTasks[index].id }) {
            let object = resultTasks[index].siYuanObject()
            resultTasks[index].dirty = false
            resultTasks[index].remoteJson = Self.jsonString(object)
            resultTasks[index].baselineJson = resultTasks[index].remoteJson
            resultTasks[index].updatedAt = now
        }
        return QinghuiBackup(tasks: resultTasks, categories: categories, projects: projects, kanbanStatuses: statuses, projectFolders: projectFolders)
    }

    private func syncCategories(_ local: [TaskCategory]) async throws -> [TaskCategory] {
        let categoryPath = root + "categories.json"
        let categoryFile = try await getFile(categoryPath)
        let remote = categoryFile.missing ? [] : try Self.parseCategories(categoryFile.data)
        let projectFile = try await getFile(root + "project.json")
        var projectData = projectFile.missing ? [String: Any]() : (try JSONSerialization.jsonObject(with: projectFile.data) as? [String: Any] ?? [:])
        let tombstones = Self.parseCategoryTombstones(projectData["_qinghuiCategoryTombstones"] as? [[String: Any]] ?? [])
        var merged = [String: TaskCategory]()
        func insert(_ category: TaskCategory) {
            guard let old = merged[category.id] else { merged[category.id] = category; return }
            if category.updatedAt > old.updatedAt || (category.updatedAt == old.updatedAt && category.deletedAt != nil && old.deletedAt == nil) {
                merged[category.id] = category
            }
        }
        remote.forEach(insert)
        tombstones.forEach(insert)
        let remoteIds = Set(remote.map(\.id))
        for category in local where remoteIds.contains(category.id) || category.id.hasPrefix("category_mobile_") || category.deletedAt != nil || categoryFile.missing {
            insert(category)
        }
        let values = Array(merged.values)
        let active = values.filter { $0.deletedAt == nil }
        if categoryFile.missing || active != remote {
            let data = try JSONSerialization.data(withJSONObject: active.map(Self.categoryObject), options: [.sortedKeys])
            try await putFile(categoryPath, filename: "categories.json", data: data)
        }
        let deleted = values.filter { $0.deletedAt != nil }
        if deleted != tombstones || (projectFile.missing && !deleted.isEmpty) {
            if deleted.isEmpty { projectData.removeValue(forKey: "_qinghuiCategoryTombstones") }
            else { projectData["_qinghuiCategoryTombstones"] = deleted.map(Self.categoryObject) }
            if !projectData.isEmpty {
                let data = try JSONSerialization.data(withJSONObject: projectData, options: [.sortedKeys])
                try await putFile(root + "project.json", filename: "project.json", data: data)
            }
        }
        return values
    }

    private func syncProjects(_ local: [TaskProject]) async throws -> [TaskProject] {
        let path = root + "project.json"
        let file = try await getFile(path)
        var data = file.missing ? [String: Any]() : (try JSONSerialization.jsonObject(with: file.data) as? [String: Any] ?? [:])
        let remoteProjects = Self.parseProjects(data)
        let remoteById = Dictionary(uniqueKeysWithValues: remoteProjects.map { ($0.id, $0) })
        var changed = false
        for project in local where project.id.hasPrefix("project_mobile_") && data[project.id] == nil {
            data[project.id] = Self.projectObject(project)
            changed = true
        }
        for project in local {
            guard var raw = data[project.id] as? [String: Any] else { continue }
            let remoteModified = remoteById[project.id]?.modifiedAt ?? 0
            if project.modifiedAt > remoteModified {
                raw["title"] = project.name; raw["name"] = project.name; raw["color"] = project.color
                raw["sort"] = project.sort; raw["folderId"] = project.folderId
                raw["archived"] = project.archived; raw["status"] = project.archived ? "archived" : "active"
                raw["updatedTime"] = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(project.modifiedAt) / 1000))
                raw["modifiedAt"] = project.modifiedAt
                changed = true
            }
            let remoteTags = Self.parseTags(raw["tags"] as? [[String: Any]] ?? [])
            let tags = Self.mergeMetadata(local: project.tags, remote: remoteTags, id: \.id) { left, _ in left }
            if tags != remoteTags { raw["tags"] = tags.map(Self.tagObject); changed = true }
            data[project.id] = raw
        }
        if changed {
            let bytes = try JSONSerialization.data(withJSONObject: data, options: [.sortedKeys])
            try await putFile(path, filename: "project.json", data: bytes)
        }
        let finalProjects = Self.parseProjects(data)
        return Self.mergeMetadata(local: local, remote: finalProjects, id: \.id) { left, right in
            var chosen = left.modifiedAt > right.modifiedAt ? left : right
            chosen.tags = Self.mergeMetadata(local: left.tags, remote: right.tags, id: \.id) { l, _ in l }
            return chosen
        }
    }

    private func readProjectFolders(fallback: [ProjectFolder]) async throws -> [ProjectFolder] {
        let file = try await getFile(root + "project_folders.json")
        guard !file.missing else { return fallback }
        let raw = try JSONSerialization.jsonObject(with: file.data) as? [[String: Any]] ?? []
        return raw.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            return ProjectFolder(id: id, name: item["name"] as? String ?? id, sort: item["sort"] as? Int ?? 0, parentId: item["parentId"] as? String ?? "", icon: item["icon"] as? String ?? "📂", collapsed: item["collapsed"] as? Bool ?? false)
        }
    }

    private func readStatuses(projects: [TaskProject], fallback: [TaskKanbanStatus]) async throws -> [TaskKanbanStatus] {
        let file = try await getFile(root + "reminder-settings.json")
        guard !file.missing else { return fallback }
        let settings = try JSONSerialization.jsonObject(with: file.data) as? [String: Any] ?? [:]
        var statuses = Self.parseStatuses(settings["globalKanbanStatuses"] as? [[String: Any]] ?? [], projectId: "")
        let projectFile = try await getFile(root + "project.json")
        if !projectFile.missing, let data = try JSONSerialization.jsonObject(with: projectFile.data) as? [String: Any] {
            for (projectId, raw) in data where !projectId.hasPrefix("_") {
                guard let project = raw as? [String: Any] else { continue }
                statuses += Self.parseStatuses(project["kanbanStatuses"] as? [[String: Any]] ?? [], projectId: projectId)
            }
        }
        return statuses.isEmpty ? fallback : statuses
    }

    private struct FileResponse { var data: Data; var missing: Bool }

    private func getFile(_ path: String) async throws -> FileResponse {
        var request = URLRequest(url: configuration.baseURL.appending(path: "/api/file/getFile"))
        request.httpMethod = "POST"
        request.setValue("Token \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["path": path])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SiYuanSyncError.http(-1, "无效响应") }
        if http.statusCode == 202 || http.statusCode == 404 {
            let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if (body?["code"] as? Int) == 404 { return FileResponse(data: Data(), missing: true) }
        }
        guard http.statusCode == 200, !data.isEmpty else { throw SiYuanSyncError.http(http.statusCode, String(decoding: data.prefix(1024), as: UTF8.self)) }
        return FileResponse(data: data, missing: false)
    }

    private func putFile(_ path: String, filename: String, json: [String: Any]) async throws {
        let data = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        try await putFile(path, filename: filename, data: data)
    }

    private func putFile(_ path: String, filename: String, data: Data) async throws {
        let boundary = "----Qinghui\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("path", path); field("isDir", "false"); field("app", "siyuan-plugin-task-note-management")
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: application/json; charset=utf-8\r\n\r\n".utf8))
        body.append(data); body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: configuration.baseURL.appending(path: "/api/file/putFile"))
        request.httpMethod = "POST"
        request.setValue("Token \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (responseData, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SiYuanSyncError.http((response as? HTTPURLResponse)?.statusCode ?? -1, String(decoding: responseData.prefix(1024), as: UTF8.self))
        }
        if let result = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
           let code = result["code"] as? Int, code != 0 {
            throw SiYuanSyncError.http(code, "SiYuan 未确认保存")
        }
    }

    private static func parseCategories(_ data: Data) throws -> [TaskCategory] {
        let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        return rows.compactMap { raw in
            guard let id = raw["id"] as? String else { return nil }
            return TaskCategory(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#27AE60", icon: raw["icon"] as? String ?? "", updatedAt: (raw["updatedAt"] as? NSNumber)?.int64Value ?? 0)
        }
    }

    private static func parseCategoryTombstones(_ rows: [[String: Any]]) -> [TaskCategory] {
        rows.compactMap { raw in
            guard let id = raw["id"] as? String, let deletedAt = (raw["deletedAt"] as? NSNumber)?.int64Value else { return nil }
            return TaskCategory(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#27AE60", icon: raw["icon"] as? String ?? "", updatedAt: (raw["updatedAt"] as? NSNumber)?.int64Value ?? deletedAt, deletedAt: deletedAt)
        }
    }

    private static func parseProjects(_ data: [String: Any]) -> [TaskProject] {
        data.compactMap { id, value in
            guard !id.hasPrefix("_"), let raw = value as? [String: Any], raw["isSubscription"] as? Bool != true else { return nil }
            let updatedAt = parseTimestamp(raw["modifiedAt"] ?? raw["updatedAt"] ?? raw["updatedTime"])
            let tags = parseTags(raw["tags"] as? [[String: Any]] ?? [])
            return TaskProject(id: id, name: raw["title"] as? String ?? raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#5479D4", sort: raw["sort"] as? Int ?? 0, folderId: raw["folderId"] as? String ?? "", tags: tags, modifiedAt: updatedAt, archived: raw["archived"] as? Bool == true || raw["status"] as? String == "archived")
        }
    }

    private static func parseTags(_ rows: [[String: Any]]) -> [ProjectTag] {
        rows.compactMap { raw in
            guard let id = raw["id"] as? String else { return nil }
            return ProjectTag(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#5479D4")
        }
    }

    private static func parseStatuses(_ rows: [[String: Any]], projectId: String) -> [TaskKanbanStatus] {
        rows.compactMap { raw in
            guard let id = raw["id"] as? String else { return nil }
            return TaskKanbanStatus(id: id, name: raw["name"] as? String ?? id, color: raw["color"] as? String ?? "#5479D4", icon: raw["icon"] as? String ?? "", isFixed: raw["isFixed"] as? Bool ?? false, sort: raw["sort"] as? Int ?? 0, projectId: projectId)
        }
    }

    private static func categoryObject(_ category: TaskCategory) -> [String: Any] {
        ["id": category.id, "name": category.name, "color": category.color, "icon": category.icon, "updatedAt": category.updatedAt]
    }

    private static func projectObject(_ project: TaskProject) -> [String: Any] {
        let now = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(project.modifiedAt) / 1000))
        return ["id": project.id, "title": project.name, "name": project.name, "status": project.archived ? "archived" : "active", "archived": project.archived, "color": project.color, "priority": "none", "sort": project.sort, "folderId": project.folderId, "createdTime": now, "updatedTime": now, "modifiedAt": project.modifiedAt, "tags": project.tags.map(tagObject)]
    }

    private static func tagObject(_ tag: ProjectTag) -> [String: Any] { ["id": tag.id, "name": tag.name, "color": tag.color] }

    private static func parseTimestamp(_ value: Any?) -> Int64 {
        if let number = value as? NSNumber { return number.int64Value }
        if let string = value as? String, let date = ISO8601DateFormatter().date(from: string) { return Int64(date.timeIntervalSince1970 * 1000) }
        return 0
    }

    private static func mergeMetadata<T, ID: Hashable>(local: [T], remote: [T], id: (T) -> ID, resolve: (T, T) -> T) -> [T] {
        let l = Dictionary(uniqueKeysWithValues: local.map { (id($0), $0) })
        let r = Dictionary(uniqueKeysWithValues: remote.map { (id($0), $0) })
        return Set(l.keys).union(r.keys).compactMap { key in
            guard let left = l[key] else { return r[key] }
            guard let right = r[key] else { return left }
            return resolve(left, right)
        }
    }

    private static func canonical(_ value: Any?) -> String {
        guard let value, let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func jsonString(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
