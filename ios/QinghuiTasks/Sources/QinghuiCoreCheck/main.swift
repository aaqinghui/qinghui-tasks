import Foundation
import QinghuiTasksCore

@main
struct QinghuiCoreCheck {
    static func main() async throws {
        let task = QinghuiTask(
            id: "ios-roundtrip-\(UUID().uuidString.lowercased())",
            title: "跨端备份验证",
            checklistItemsJson: "[{\"id\":\"step\",\"title\":\"检查\",\"completed\":true}]",
            tagIdsJson: "[\"work-tag\"]",
            dueDate: "2026-10-17",
            priority: "high",
            projectId: "project_mobile_test",
            pinned: true
        )
        let backup = QinghuiBackup(
            tasks: [task],
            categories: TaskCategory.defaults,
            projects: [.inbox, TaskProject(id: "project_mobile_test", name: "测试项目", modifiedAt: 42)],
            kanbanStatuses: TaskKanbanStatus.defaults,
            taskFiltersJson: "[{\"id\":\"filter-ios\",\"name\":\"工作\",\"criteria\":{}}]"
        )
        let decoded = try QinghuiBackup.decode(backup.encoded())
        precondition(decoded.tasks.first?.id == task.id)
        precondition(decoded.tasks.first?.checklistItems.first?.title == "检查")
        precondition(decoded.tasks.first?.tagIds == ["work-tag"])
        precondition(decoded.tasks.first?.pinned == true)
        precondition(decoded.taskFiltersJson.contains("filter-ios"))
        precondition(decoded.projects.last?.modifiedAt == 42)
        let remoteBackup = QinghuiBackup(
            tasks: [],
            categories: TaskCategory.defaults,
            projects: [.inbox],
            taskFiltersJson: "[{\"id\":\"filter-remote\",\"name\":\"远程\",\"version\":1,\"updatedAt\":1}]"
        )
        let mergedFilters = try SyncMerger.merge(local: backup, remote: remoteBackup).taskFiltersJson
        precondition(mergedFilters.contains("filter-ios"))
        precondition(mergedFilters.contains("filter-remote"))

        let repeatTask = QinghuiTask(
            id: "repeat-ios-test",
            title: "每日任务",
            dueDate: "2026-10-17",
            repeatJson: "{\"enabled\":true,\"type\":\"daily\",\"interval\":1,\"endType\":\"never\"}"
        )
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let repeatStart = dateFormatter.date(from: "2026-10-17")!
        let repeatEnd = Calendar.current.date(byAdding: .day, value: 2, to: repeatStart)!
        let occurrences = repeatTask.repeatOccurrences(from: repeatStart, through: repeatEnd)
        precondition(occurrences.count == 3)
        let completedSeries = repeatTask.withRepeatInstanceCompletion("2026-10-18", completed: true)
        precondition(completedSeries.repeatOccurrences(from: repeatStart, through: repeatEnd).first { $0.repeatInstanceDate == "2026-10-18" }?.completed == true)
        let skippedSeries = repeatTask.withRepeatInstanceSkipped("2026-10-18")
        precondition(skippedSeries.repeatOccurrences(from: repeatStart, through: repeatEnd).count == 2)
        var movedOccurrence = repeatTask
        movedOccurrence.title = "调整后的实例"
        movedOccurrence.dueDate = "2026-10-20"
        let movedSeries = repeatTask.withRepeatInstanceEdits("2026-10-17", occurrence: movedOccurrence)
        let movedDate = dateFormatter.date(from: "2026-10-20")!
        let moved = movedSeries.repeatOccurrences(from: movedDate, through: movedDate)
        precondition(moved.contains { $0.repeatInstanceDate == "2026-10-17" && $0.dueDate == "2026-10-20" && $0.title == "调整后的实例" })

        var legacyTask = task.backupObject()
        legacyTask.removeValue(forKey: "checklistItemsJson")
        legacyTask.removeValue(forKey: "tagIdsJson")
        let siYuanSnapshot: [String: Any] = [
            "checklistItems": [["id": "step", "title": "检查", "completed": true]],
            "tagIds": ["work-tag"],
        ]
        legacyTask["remoteJson"] = String(decoding: try JSONSerialization.data(withJSONObject: siYuanSnapshot), as: UTF8.self)
        let legacyDecoded = try QinghuiTask(backupObject: legacyTask)
        precondition(legacyDecoded.checklistItems.first?.title == "检查")
        precondition(legacyDecoded.tagIds == ["work-tag"])

        let dbURL = FileManager.default.temporaryDirectory.appendingPathComponent("qinghui-ios-core-check-\(UUID().uuidString).db")
        defer {
            try? FileManager.default.removeItem(at: dbURL)
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: dbURL.path + "-wal"))
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: dbURL.path + "-shm"))
        }
        let store = try SQLiteTaskStore(url: dbURL)
        try store.save(task)
        let storedTask = try store.tasks().first
        precondition(storedTask == task)

        if let endpointString = ProcessInfo.processInfo.environment["QINGHUI_S3_ENDPOINT"],
           let endpoint = URL(string: endpointString),
           let accessKey = ProcessInfo.processInfo.environment["QINGHUI_S3_ACCESS_KEY"],
           let secret = ProcessInfo.processInfo.environment["QINGHUI_S3_SECRET"] {
            let config = S3ConnectionConfig(
                endpoint: endpoint,
                bucket: ProcessInfo.processInfo.environment["QINGHUI_S3_BUCKET"] ?? "qinghui-test",
                objectKey: "qinghui/tasks.json",
                region: "us-east-1",
                accessKeyId: accessKey,
                secretAccessKey: secret
            )
            _ = try await S3SyncClient(configuration: config).sync(local: backup)
            print("iOS S3 签名与条件写入验证通过")
        }

        if let baseURLString = ProcessInfo.processInfo.environment["QINGHUI_SIYUAN_URL"],
           let baseURL = URL(string: baseURLString),
           let token = ProcessInfo.processInfo.environment["QINGHUI_SIYUAN_TOKEN"] {
            _ = try await SiYuanSyncClient(configuration: SiYuanConnectionConfig(baseURL: baseURL, token: token)).sync(local: backup)
            print("iOS SiYuan JSON 同步验证通过")
        }
        print("iOS 核心备份与 SQLite 往返验证通过")
    }
}
