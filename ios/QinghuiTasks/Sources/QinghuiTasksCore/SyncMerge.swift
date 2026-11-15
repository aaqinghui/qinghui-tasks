import Foundation

public enum SyncMergeError: Error, LocalizedError {
    case taskConflict(String)

    public var errorDescription: String? {
        switch self {
        case .taskConflict(let title): "同步冲突：任务“\(title)”两端内容同时变化"
        }
    }
}

public enum SyncMerger {
    public static func merge(local: QinghuiBackup, remote: QinghuiBackup?) throws -> QinghuiBackup {
        let localTasks = Dictionary(uniqueKeysWithValues: local.tasks.map { ($0.id, $0) })
        let remoteTasks = Dictionary(uniqueKeysWithValues: (remote?.tasks ?? []).map { ($0.id, $0) })
        var tasks: [QinghuiTask] = []
        for id in Set(localTasks.keys).union(remoteTasks.keys).sorted() {
            guard let localTask = localTasks[id] else { if let remoteTask = remoteTasks[id] { tasks.append(remoteTask) }; continue }
            guard let remoteTask = remoteTasks[id] else { tasks.append(localTask); continue }
            if localTask.updatedAt > remoteTask.updatedAt { tasks.append(localTask); continue }
            if remoteTask.updatedAt > localTask.updatedAt { tasks.append(remoteTask); continue }
            if equivalentTask(localTask, remoteTask) { tasks.append(localTask) }
            else { throw SyncMergeError.taskConflict(localTask.title) }
        }

        let categories = mergeByID(local.categories, remote?.categories ?? [], id: \.id) { left, right in
            if left.updatedAt > right.updatedAt { return left }
            if right.updatedAt > left.updatedAt { return right }
            if left.deletedAt != nil { return left }
            if right.deletedAt != nil { return right }
            return left
        }
        let projects = mergeByID(local.projects, remote?.projects ?? [], id: \.id) { left, right in
            var result = left.modifiedAt >= right.modifiedAt ? left : right
            result.tags = mergeByID(left.tags, right.tags, id: \.id) { local, _ in local }
            return result
        }
        let statuses = mergeByID(local.kanbanStatuses, remote?.kanbanStatuses ?? [], id: { "\($0.projectId)::\($0.id)" }) { local, _ in local }
            .sorted { ($0.projectId, $0.sort, $0.id) < ($1.projectId, $1.sort, $1.id) }
        let folders = mergeByID(local.projectFolders, remote?.projectFolders ?? [], id: \.id) { local, _ in local }
            .sorted { ($0.parentId, $0.sort, $0.name) < ($1.parentId, $1.sort, $1.name) }
        return QinghuiBackup(
            tasks: tasks,
            categories: categories,
            projects: projects,
            kanbanStatuses: statuses,
            projectFolders: folders,
            taskFiltersJson: mergeTaskFiltersJson(local.taskFiltersJson, remote?.taskFiltersJson ?? "")
        )
    }

    public static func sameContent(_ first: QinghuiBackup, _ second: QinghuiBackup) -> Bool {
        first.tasks.map(normalizedForSyncComparison).sorted { $0.id < $1.id } == second.tasks.map(normalizedForSyncComparison).sorted { $0.id < $1.id } &&
        first.categories.sorted { $0.id < $1.id } == second.categories.sorted { $0.id < $1.id } &&
        first.projects.map(normalizedProject).sorted { $0.id < $1.id } == second.projects.map(normalizedProject).sorted { $0.id < $1.id } &&
        first.kanbanStatuses.sorted { ($0.projectId, $0.id) < ($1.projectId, $1.id) } == second.kanbanStatuses.sorted { ($0.projectId, $0.id) < ($1.projectId, $1.id) } &&
        first.projectFolders.sorted { $0.id < $1.id } == second.projectFolders.sorted { $0.id < $1.id } &&
        first.taskFiltersJson == second.taskFiltersJson
    }

    private static func equivalentTask(_ first: QinghuiTask, _ second: QinghuiTask) -> Bool {
        var lhs = normalizedForSyncComparison(first)
        var rhs = normalizedForSyncComparison(second)
        lhs.dirty = false; rhs.dirty = false
        lhs.conflictRemoteJson = ""; rhs.conflictRemoteJson = ""
        lhs.conflictRemoteDeleted = false; rhs.conflictRemoteDeleted = false
        return lhs == rhs
    }

    private static func normalizedForSyncComparison(_ source: QinghuiTask) -> QinghuiTask {
        var task = source
        task.remoteJson = ""
        task.baselineJson = ""
        task.checklistItemsJson = canonicalJSON(task.checklistItemsJson)
        task.tagIdsJson = canonicalJSON(task.tagIdsJson)
        task.reminderTimesJson = canonicalJSON(task.reminderTimesJson)
        task.repeatJson = canonicalJSON(task.repeatJson)
        return task
    }

    private static func normalizedProject(_ source: TaskProject) -> TaskProject {
        var project = source
        project.tags.sort { $0.id < $1.id }
        return project
    }

    private static func canonicalJSON(_ raw: String) -> String {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let normalized = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]) else { return raw }
        return String(decoding: normalized, as: UTF8.self)
    }

    private static func mergeTaskFiltersJson(_ local: String, _ remote: String) -> String {
        let decode: (String) -> [[String: Any]]? = { raw in
            guard !raw.isEmpty,
                  let data = raw.data(using: .utf8),
                  let values = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return raw.isEmpty ? [] : nil
            }
            return values
        }
        guard let localFilters = decode(local), let remoteFilters = decode(remote) else {
            return local.isEmpty ? remote : local
        }
        var merged: [String: [String: Any]] = [:]
        for filter in remoteFilters + localFilters {
            guard let id = filter["id"] as? String, !id.isEmpty else { continue }
            guard let existing = merged[id] else {
                merged[id] = filter
                continue
            }
            let existingUpdated = (existing["updatedAt"] as? NSNumber)?.int64Value ?? 0
            let candidateUpdated = (filter["updatedAt"] as? NSNumber)?.int64Value ?? 0
            let existingVersion = (existing["version"] as? NSNumber)?.int64Value ?? 0
            let candidateVersion = (filter["version"] as? NSNumber)?.int64Value ?? 0
            if candidateUpdated > existingUpdated ||
                (candidateUpdated == existingUpdated && candidateVersion > existingVersion) {
                merged[id] = filter
            }
        }
        let values = merged.values.sorted {
            let leftName = ($0["name"] as? String ?? "").lowercased()
            let rightName = ($1["name"] as? String ?? "").lowercased()
            if leftName != rightName { return leftName < rightName }
            return ($0["id"] as? String ?? "") < ($1["id"] as? String ?? "")
        }
        guard !values.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]) else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func mergeByID<T, ID: Hashable>(_ local: [T], _ remote: [T], id: (T) -> ID, resolve: (T, T) -> T) -> [T] {
        let localMap = Dictionary(uniqueKeysWithValues: local.map { (id($0), $0) })
        let remoteMap = Dictionary(uniqueKeysWithValues: remote.map { (id($0), $0) })
        return Set(localMap.keys).union(remoteMap.keys).compactMap { key in
            guard let left = localMap[key] else { return remoteMap[key] }
            guard let right = remoteMap[key] else { return left }
            return resolve(left, right)
        }
    }
}
