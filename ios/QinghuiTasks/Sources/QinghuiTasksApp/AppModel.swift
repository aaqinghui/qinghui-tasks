import Foundation
import Observation
import UserNotifications
import QinghuiTasksCore

enum TaskTab: String, CaseIterable, Identifiable {
    case inbox = "收件箱"
    case today = "今天"
    case upcoming = "未来"
    case lists = "清单"

    var id: String { rawValue }
    var systemImage: String {
        switch self {
        case .inbox: "tray"
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .lists: "list.bullet"
        }
    }
}

enum TaskPriority: String, CaseIterable, Identifiable {
    case none, low, medium, high
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "无"
        case .low: "低"
        case .medium: "中"
        case .high: "高"
        }
    }
}

@MainActor
@Observable
final class TaskListModel {
    private(set) var tasks: [QinghuiTask] = []
    var categories: [TaskCategory] = TaskCategory.defaults
    var projects: [TaskProject] = [.inbox]
    var folders: [ProjectFolder] = []
    var statuses: [TaskKanbanStatus] = TaskKanbanStatus.defaults
    var errorMessage: String?
    var syncStatus = ""
    var isSyncing = false
    @ObservationIgnored private var syncQueued = false

    @ObservationIgnored private var store: SQLiteTaskStore?

    init() {
        do {
            let database = try SQLiteTaskStore(url: SQLiteTaskStore.defaultURL())
            store = database
            let backup = try database.loadBackup()
            tasks = backup.tasks.filter { !$0.deleted }
            categories = backup.categories.filter { $0.deletedAt == nil }
            projects = backup.projects
            folders = backup.projectFolders
            statuses = backup.kanbanStatuses
            tasks.forEach(scheduleNotifications)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func visibleTasks(for tab: TaskTab, date: Date = .now, projectId: String = "全部", categoryId: String = "全部", tagId: String = "全部", search: String = "") -> [QinghuiTask] {
        let day = Self.dateString(date)
        let calendar = Calendar.current
        let candidates: [QinghuiTask]
        if search.isEmpty && tab == .today {
            let start = calendar.date(byAdding: .day, value: -30, to: calendar.startOfDay(for: date)) ?? date
            let end = calendar.startOfDay(for: date)
            candidates = tasks.flatMap { task in task.supportsRepeatExpansion ? task.repeatOccurrences(from: start, through: end) : [task] }
        } else if search.isEmpty && tab == .upcoming {
            let start = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) ?? .now
            let end = calendar.date(byAdding: .day, value: 60, to: start) ?? start
            candidates = tasks.flatMap { task in task.supportsRepeatExpansion ? task.repeatOccurrences(from: start, through: end) : [task] }
        } else {
            candidates = tasks
        }
        return candidates.filter { task in
            let matchesTab: Bool
            switch tab {
            case .inbox:
                matchesTab = task.projectId == "inbox"
            case .today:
                matchesTab = task.dueDate == day || (task.endDate >= day && task.dueDate <= day && !task.dueDate.isEmpty)
            case .upcoming:
                matchesTab = task.dueDate > day || task.endDate > day
            case .lists:
                matchesTab = projectId == "全部" ? projects.first(where: { $0.id == task.projectId })?.archived != true : task.projectId == projectId
            }
            guard matchesTab else { return false }
            if tab == .lists && categoryId != "全部" && task.categoryId != categoryId { return false }
            if tab == .lists && tagId != "全部" && !task.tagIds.contains(tagId) { return false }
            if !search.isEmpty {
                let tagNames = projects.first(where: { $0.id == task.projectId })?.tags.filter { task.tagIds.contains($0.id) }.map(\.name) ?? []
                let checklist = task.checklistItems.map(\.title)
                guard ([task.title, task.note, task.url] + tagNames + checklist).contains(where: { $0.localizedCaseInsensitiveContains(search) }) else { return false }
            }
            return true
        }.sorted {
            if $0.completed != $1.completed { return !$0.completed }
            if $0.dueDate != $1.dueDate { return $0.dueDate < $1.dueDate }
            return $0.dueTime < $1.dueTime
        }
    }

    func quickAdd(title: String, tab: TaskTab, date: Date, projectId: String) {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        var task = QinghuiTask(title: cleaned)
        if tab == .today { task.dueDate = Self.dateString(date) }
        if tab == .lists && projectId != "全部" { task.projectId = projectId }
        persist(task)
    }

    func save(_ task: QinghuiTask) {
        if let seriesId = task.repeatSeriesId,
           let instanceDate = task.repeatInstanceDate,
           let series = tasks.first(where: { $0.id == seriesId }) {
            persist(series.withRepeatInstanceEdits(instanceDate, occurrence: task))
            return
        }
        var updated = task
        updated.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        updated.dirty = true
        persist(updated)
    }

    func synchronize(siyuanURL: String, siyuanToken: String, s3: S3ConnectionConfig?) async {
        guard !isSyncing else { syncQueued = true; return }
        guard !siyuanURL.isEmpty || s3 != nil else { syncStatus = "尚未配置同步服务"; return }
        isSyncing = true
        defer {
            isSyncing = false
            if syncQueued {
                syncQueued = false
                Task { await syncFromSavedSettings() }
            }
        }
        do {
            guard let store else { throw SQLiteTaskStoreError.open("本地数据库未初始化") }
            var backup = try store.loadBackup()
            var summaries: [String] = []
            var failures: [String] = []
            if !siyuanURL.isEmpty, !siyuanToken.isEmpty, let url = URL(string: siyuanURL) {
                do {
                    backup = try await SiYuanSyncClient(configuration: SiYuanConnectionConfig(baseURL: url, token: siyuanToken)).sync(local: backup)
                    summaries.append("思源完成")
                } catch { failures.append("思源：\(error.localizedDescription)") }
            }
            if let s3 {
                do {
                    backup = try await S3SyncClient(configuration: s3).sync(local: backup)
                    summaries.append("S3 完成")
                } catch { failures.append("S3：\(error.localizedDescription)") }
            }
            if !summaries.isEmpty {
                let latestLocal = try store.loadBackup()
                backup = try SyncMerger.merge(local: latestLocal, remote: backup)
                try store.saveBackup(backup)
                reload()
            }
            if failures.isEmpty { syncStatus = "同步完成：\(summaries.joined(separator: "、"))" }
            else { syncStatus = "同步失败：\(failures.joined(separator: "；"))" }
        } catch {
            syncStatus = "同步失败：\(error.localizedDescription)"
        }
    }

    func syncFromSavedSettings() async {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "sync.autoEnabled") == nil || defaults.bool(forKey: "sync.autoEnabled") else { return }
        let siyuanURL = defaults.string(forKey: "siyuan.baseURL") ?? ""
        let token = KeychainCredentialStore.load(service: "com.qinghui.tasks", account: "siyuan-token") ?? ""
        let endpoint = defaults.string(forKey: "s3.endpoint") ?? ""
        let bucket = defaults.string(forKey: "s3.bucket") ?? ""
        let accessKey = defaults.string(forKey: "s3.accessKey") ?? ""
        let secret = KeychainCredentialStore.load(service: "com.qinghui.tasks", account: "s3-secret") ?? ""
        let s3: S3ConnectionConfig? = if let url = URL(string: endpoint), !bucket.isEmpty, !accessKey.isEmpty, !secret.isEmpty {
            S3ConnectionConfig(
                endpoint: url,
                bucket: bucket,
                objectKey: defaults.string(forKey: "s3.objectKey") ?? "qinghui/tasks.json",
                region: defaults.string(forKey: "s3.region") ?? "us-east-1",
                accessKeyId: accessKey,
                secretAccessKey: secret
            )
        } else { nil }
        if (!siyuanURL.isEmpty && !token.isEmpty) || s3 != nil {
            await synchronize(siyuanURL: siyuanURL, siyuanToken: token, s3: s3)
        }
    }

    func toggle(_ task: QinghuiTask) {
        if let seriesId = task.repeatSeriesId,
           let instanceDate = task.repeatInstanceDate,
           let series = tasks.first(where: { $0.id == seriesId }) {
            persist(series.withRepeatInstanceCompletion(instanceDate, completed: !task.completed))
            return
        }
        var updated = task
        updated.completed.toggle()
        updated.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        updated.dirty = true
        persist(updated)
    }

    func delete(_ task: QinghuiTask) {
        if let seriesId = task.repeatSeriesId,
           let instanceDate = task.repeatInstanceDate,
           let series = tasks.first(where: { $0.id == seriesId }) {
            persist(series.withRepeatInstanceSkipped(instanceDate))
            return
        }
        var updated = task
        updated.deleted = true
        updated.dirty = true
        updated.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        persist(updated)
    }

    func saveProject(_ project: TaskProject) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) { projects[index] = project }
        else { projects.append(project) }
        persistMetadata()
    }

    func saveCategory(_ category: TaskCategory) {
        if let index = categories.firstIndex(where: { $0.id == category.id }) { categories[index] = category }
        else { categories.append(category) }
        persistMetadata()
    }

    func saveMetadata() { persistMetadata() }

    static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private func persist(_ task: QinghuiTask) {
        do {
            try store?.save(task)
            if task.deleted { tasks.removeAll { $0.id == task.id } }
            else if let index = tasks.firstIndex(where: { $0.id == task.id }) { tasks[index] = task }
            else { tasks.append(task) }
            scheduleNotifications(task)
            errorMessage = nil
            if UserDefaults.standard.object(forKey: "sync.autoEnabled") == nil || UserDefaults.standard.bool(forKey: "sync.autoEnabled") {
                Task { await syncFromSavedSettings() }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reload() {
        do {
            let backup = try store?.loadBackup()
            tasks = backup?.tasks.filter { !$0.deleted } ?? []
            categories = backup?.categories.filter { $0.deletedAt == nil } ?? TaskCategory.defaults
            projects = backup?.projects ?? [.inbox]
            folders = backup?.projectFolders ?? []
            statuses = backup?.kanbanStatuses ?? TaskKanbanStatus.defaults
            tasks.forEach(scheduleNotifications)
        } catch { errorMessage = error.localizedDescription }
    }

    private func scheduleNotifications(_ task: QinghuiTask) {
        let prefix = "qinghui.\(task.id)."
        UNUserNotificationCenter.current().getPendingNotificationRequests { pending in
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix(prefix) }.map(\.identifier))
            guard !task.completed, !task.deleted else { return }
            let today = Calendar.current.startOfDay(for: .now)
            let horizon = Calendar.current.date(byAdding: .day, value: 45, to: today) ?? today
            let occurrences = task.supportsRepeatExpansion ? task.repeatOccurrences(from: today, through: horizon, maximum: 100) : [task]
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
            var scheduled = 0
            for occurrence in occurrences where !occurrence.completed && !occurrence.deleted {
                let day = occurrence.dueDate.isEmpty ? occurrence.endDate : occurrence.dueDate
                guard !day.isEmpty else { continue }
                var reminderTimes = QinghuiTask.decodeAnyArray(occurrence.reminderTimesJson).compactMap { value -> String? in
                    if let string = value as? String { return string }
                    return (value as? [String: Any])?["time"] as? String
                }
                let scheduledTime = occurrence.dueTime.isEmpty ? occurrence.endTime : occurrence.dueTime
                if !scheduledTime.isEmpty { reminderTimes.insert(scheduledTime, at: 0) }
                for (slot, time) in Array(Set(reminderTimes)).enumerated() {
                    guard scheduled < 32 else { return }
                    let formatter = DateFormatter()
                    formatter.locale = Locale(identifier: "en_US_POSIX")
                    formatter.timeZone = .current
                    formatter.dateFormat = "yyyy-MM-dd H:mm"
                    guard let fireDate = formatter.date(from: "\(day) \(time)"), fireDate > .now else { continue }
                    let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                    let content = UNMutableNotificationContent()
                    content.title = occurrence.title
                    content.body = occurrence.note.isEmpty ? "清辉清单提醒" : occurrence.note
                    content.sound = .default
                    let originalDate = occurrence.repeatInstanceDate ?? "once"
                    let request = UNNotificationRequest(identifier: "\(prefix)\(originalDate).\(slot)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
                    UNUserNotificationCenter.current().add(request)
                    scheduled += 1
                }
            }
        }
    }

    private func persistMetadata() {
        do {
            try store?.saveMetadata(categories, key: "categories")
            try store?.saveMetadata(projects, key: "projects")
            try store?.saveMetadata(statuses, key: "kanbanStatuses")
            try store?.saveMetadata(folders, key: "projectFolders")
            errorMessage = nil
            if UserDefaults.standard.object(forKey: "sync.autoEnabled") == nil || UserDefaults.standard.bool(forKey: "sync.autoEnabled") {
                Task { await syncFromSavedSettings() }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
