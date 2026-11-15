import Foundation

public extension QinghuiTask {
    var supportsRepeatExpansion: Bool {
        let repeatRule = Self.decodeObject(repeatJson)
        return (repeatRule["enabled"] as? Bool == true) && ["daily", "weekly", "monthly", "yearly"].contains(repeatRule["type"] as? String ?? "") && !dueDate.isEmpty
    }

    func repeatOccurrences(from start: Date, through end: Date, maximum: Int = 500) -> [QinghuiTask] {
        guard supportsRepeatExpansion,
              let baseDate = Self.parseDate(dueDate), baseDate <= end else { return [] }
        let rule = Self.decodeObject(repeatJson)
        let type = rule["type"] as? String ?? ""
        let interval = max(1, rule["interval"] as? Int ?? 1)
        let endType = rule["endType"] as? String ?? "never"
        let repeatEnd = endType == "date" ? Self.parseDate(rule["endDate"] as? String ?? "") : nil
        let endCount = endType == "count" ? (rule["endCount"] as? Int ?? 0) : 0
        let excluded = Set(rule["excludeDates"] as? [String] ?? [])
        let instances = rule["instances"] as? [String: [String: Any]] ?? [:]
        var results = [QinghuiTask]()
        var occurrenceCount = 0
        var cursor = baseDate
        let calendar = Calendar(identifier: .gregorian)
        let hardStop = calendar.date(byAdding: .day, value: 100_000, to: baseDate) ?? end
        let finalDay = min(end, repeatEnd ?? end, hardStop)

        while cursor <= finalDay && results.count < maximum {
            let originalDate = Self.dateString(cursor)
            let state = instances[originalDate] ?? [:]
            let isExcluded = excluded.contains(originalDate) || (state["deleted"] as? Bool == true) || (state["date"] is NSNull)
            if !isExcluded && matches(cursor, base: baseDate, type: type, interval: interval, rule: rule) {
                occurrenceCount += 1
                if endCount == 0 || occurrenceCount <= endCount {
                    let dueDate = Self.overrideString(state, key: "date", fallback: originalDate)
                    guard !dueDate.isEmpty else { cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? finalDay.addingTimeInterval(86_400); continue }
                    if let resolvedDate = Self.parseDate(dueDate), resolvedDate >= start, resolvedDate <= end {
                        results.append(makeOccurrence(originalDate: originalDate, dueDate: dueDate, state: state))
                    }
                }
                if endCount > 0 && occurrenceCount >= endCount { break }
            }
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? finalDay.addingTimeInterval(86_400)
        }
        return results
    }

    func withRepeatInstanceCompletion(_ date: String, completed: Bool) -> QinghuiTask {
        var copy = self
        var repeatRule = Self.decodeObject(repeatJson)
        var instances = repeatRule["instances"] as? [String: [String: Any]] ?? [:]
        var state = instances[date] ?? [:]
        state["completed"] = completed
        if completed { state["completedTime"] = ISO8601DateFormatter().string(from: Date()) }
        else { state.removeValue(forKey: "completedTime") }
        state["modifiedAt"] = ISO8601DateFormatter().string(from: Date())
        instances[date] = state
        repeatRule["instances"] = instances
        copy.repeatJson = Self.jsonString(repeatRule)
        copy.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        copy.dirty = true
        return copy
    }

    func withRepeatInstanceSkipped(_ date: String) -> QinghuiTask {
        var copy = self
        var repeatRule = Self.decodeObject(repeatJson)
        var excluded = repeatRule["excludeDates"] as? [String] ?? []
        if !excluded.contains(date) { excluded.append(date) }
        repeatRule["excludeDates"] = excluded
        var instances = repeatRule["instances"] as? [String: [String: Any]] ?? [:]
        instances.removeValue(forKey: date)
        repeatRule["instances"] = instances
        copy.repeatJson = Self.jsonString(repeatRule)
        copy.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        copy.dirty = true
        return copy
    }

    func withRepeatInstanceEdits(_ date: String, occurrence: QinghuiTask) -> QinghuiTask {
        var copy = self
        var repeatRule = Self.decodeObject(repeatJson)
        var instances = repeatRule["instances"] as? [String: [String: Any]] ?? [:]
        var state = instances[date] ?? [:]
        state["title"] = occurrence.title
        state["note"] = occurrence.note
        if occurrence.dueDate.isEmpty { state.removeValue(forKey: "date") }
        else { state["date"] = occurrence.dueDate }
        state["time"] = occurrence.dueTime.isEmpty ? NSNull() : occurrence.dueTime as Any
        state["endDate"] = occurrence.endDate.isEmpty ? NSNull() : occurrence.endDate as Any
        state["endTime"] = occurrence.endTime.isEmpty ? NSNull() : occurrence.endTime as Any
        state["url"] = occurrence.url.isEmpty ? NSNull() : occurrence.url as Any
        state["checklistItems"] = Self.decodeAnyArray(occurrence.checklistItemsJson)
        state["tagIds"] = occurrence.tagIds
        state["priority"] = occurrence.priority
        state["kanbanStatus"] = occurrence.kanbanStatus.isEmpty ? NSNull() : occurrence.kanbanStatus as Any
        state["categoryId"] = occurrence.categoryId
        state["projectId"] = occurrence.projectId
        state["modifiedAt"] = ISO8601DateFormatter().string(from: Date())
        instances[date] = state
        repeatRule["instances"] = instances
        copy.repeatJson = Self.jsonString(repeatRule)
        copy.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        copy.dirty = true
        return copy
    }

    private func makeOccurrence(originalDate: String, dueDate: String, state: [String: Any]) -> QinghuiTask {
        func string(_ key: String, _ fallback: String) -> String { Self.overrideString(state, key: key, fallback: fallback) }
        return QinghuiTask(
            id: "\(id)::\(originalDate)",
            title: string("title", title),
            note: string("note", note),
            checklistItemsJson: Self.jsonString(state["checklistItems"] ?? Self.decodeAnyArray(checklistItemsJson)),
            tagIdsJson: Self.jsonString(state["tagIds"] ?? tagIds),
            dueDate: dueDate,
            dueTime: string("time", dueTime),
            endDate: string("endDate", endDate),
            endTime: string("endTime", endTime),
            url: string("url", url),
            reminderTimesJson: Self.jsonString(state["reminderTimes"] ?? Self.decodeAnyArray(reminderTimesJson)),
            repeatJson: repeatJson,
            priority: state["priority"] as? String ?? priority,
            kanbanStatus: string("kanbanStatus", kanbanStatus),
            categoryId: string("categoryId", categoryId),
            projectId: string("projectId", projectId),
            parentId: parentId,
            completed: state["completed"] as? Bool ?? false,
            pinned: pinned,
            createdAt: createdAt,
            updatedAt: (state["updatedAt"] as? NSNumber)?.int64Value ?? 0,
            dirty: false,
            deleted: false,
            conflictRemoteJson: "",
            conflictRemoteDeleted: false,
            remoteJson: remoteJson,
            baselineJson: baselineJson,
            repeatSeriesId: id,
            repeatInstanceDate: originalDate
        )
    }

    private func matches(_ date: Date, base: Date, type: String, interval: Int, rule: [String: Any]) -> Bool {
        let calendar = Calendar(identifier: .gregorian)
        let dayOffset = calendar.dateComponents([.day], from: base, to: date).day ?? -1
        guard dayOffset >= 0 else { return false }
        switch type {
        case "daily": return dayOffset % interval == 0
        case "weekly":
            let weekDays = rule["weekDays"] as? [Int] ?? []
            let baseWeekday = (calendar.component(.weekday, from: base) + 6) % 7
            let weekday = (calendar.component(.weekday, from: date) + 6) % 7
            return (dayOffset / 7) % interval == 0 && (weekDays.isEmpty ? weekday == baseWeekday : weekDays.contains(weekday))
        case "monthly":
            let a = calendar.dateComponents([.year, .month], from: base)
            let b = calendar.dateComponents([.year, .month], from: date)
            let months = ((b.year ?? 0) - (a.year ?? 0)) * 12 + (b.month ?? 0) - (a.month ?? 0)
            return months >= 0 && months % interval == 0 && calendar.component(.day, from: date) == calendar.component(.day, from: base)
        case "yearly":
            let years = (calendar.component(.year, from: date) - calendar.component(.year, from: base))
            return years >= 0 && years % interval == 0 && calendar.component(.month, from: date) == calendar.component(.month, from: base) && calendar.component(.day, from: date) == calendar.component(.day, from: base)
        default: return false
        }
    }
}

private extension QinghuiTask {
    static func parseDate(_ raw: String) -> Date? {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.calendar = Calendar(identifier: .gregorian); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: raw)
    }

    static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.calendar = Calendar(identifier: .gregorian); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func overrideString(_ state: [String: Any], key: String, fallback: String) -> String {
        guard let value = state[key] else { return fallback }
        return value is NSNull ? "" : (value as? String ?? fallback)
    }

    static func jsonString(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
