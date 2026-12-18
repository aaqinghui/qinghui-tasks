import SwiftUI
import WidgetKit
import AppIntents

private let appGroup = "group.com.qinghui.tasks.flutter"
private let activeGeneratedAtKey = "qinghuiWidgetActiveGeneratedAt"
private let activeFileKey = "qinghuiWidgetActiveFile"
private let pendingKey = "qinghuiWidgetPending"
private let snapshotVersion = 2

struct WidgetTask: Codable {
  let taskId: String
  let occurrenceDate: String?
  let title: String
  let version: Int
  let completed: Bool
  let timeLabel: String
  let overlapping: Bool?
  let definitionKey: String
}

struct WidgetWeekDay: Codable {
  let isoDate: String
  let dayLabel: String
  let dateLabel: String
  let totalCount: Int
  let tasks: [WidgetTask]
}

struct WidgetSnapshot: Codable {
  let version: Int
  let generatedAt: Int
  let expiresAt: Int
  let utcOffsetMinutes: Int
  let dateLabel: String
  let summaryLabel: String
  let isUpcoming: Bool
  let totalCount: Int
  let tasks: [WidgetTask]
  let weekDays: [WidgetWeekDay]
  let dataSpaceId: String
  let writerGeneration: Int
}

struct QinghuiEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
  let pendingKeys: Set<String>
}

enum SnapshotLoader {
  static func load() -> WidgetSnapshot? {
    guard let defaults = UserDefaults(suiteName: appGroup),
          let fileName = defaults.string(forKey: activeFileKey),
          let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
          ) else {
      return nil
    }
    let file = container
      .appendingPathComponent("WidgetSnapshots", isDirectory: true)
      .appendingPathComponent(fileName)
    guard let data = try? Data(contentsOf: file),
          let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
          snapshot.version == snapshotVersion,
          snapshot.generatedAt == defaults.integer(forKey: activeGeneratedAtKey),
          snapshot.expiresAt > Int(Date().timeIntervalSince1970 * 1000),
          snapshot.utcOffsetMinutes == TimeZone.current.secondsFromGMT() / 60 else {
      return nil
    }
    return snapshot
  }

  static let sample = WidgetSnapshot(
    version: snapshotVersion,
    generatedAt: 0,
    expiresAt: Int.max,
    utcOffsetMinutes: TimeZone.current.secondsFromGMT() / 60,
    dateLabel: "12月19日 星期六",
    summaryLabel: "2 项待办",
    isUpcoming: false,
    totalCount: 2,
    tasks: [
      WidgetTask(
        taskId: "sample-1",
        occurrenceDate: nil,
        title: "打开应用更新今日待办",
        version: 1,
        completed: false,
        timeLabel: "今天 09:00",
        overlapping: false,
        definitionKey: "sample-definition-1"
      ),
      WidgetTask(
        taskId: "sample-2",
        occurrenceDate: nil,
        title: "查看清辉周历",
        version: 1,
        completed: false,
        timeLabel: "全天",
        overlapping: false,
        definitionKey: "sample-definition-2"
      ),
    ],
    weekDays: (0..<5).map { index in
      WidgetWeekDay(
        isoDate: "2026-12-\(19 + index)",
        dayLabel: index == 0 ? "今天" : ["周六", "周日", "周一", "周二"][index - 1],
        dateLabel: "\(19 + index)",
        totalCount: index == 0 ? 1 : 0,
        tasks: index == 0
          ? [
              WidgetTask(
                taskId: "sample-1",
                occurrenceDate: nil,
                title: "打开应用更新今日待办",
                version: 1,
                completed: false,
                timeLabel: "09:00",
                overlapping: false,
                definitionKey: "sample-definition-1"
              )
            ]
          : []
      )
    },
    dataSpaceId: "preview",
    writerGeneration: 1
  )

  static func pendingKeys() -> Set<String> {
    guard let values = UserDefaults(suiteName: appGroup)?
      .dictionary(forKey: pendingKey)?.values else {
      return []
    }
    return Set(values.compactMap { $0 as? String })
  }
}

struct QinghuiProvider: TimelineProvider {
  func placeholder(in context: Context) -> QinghuiEntry {
    QinghuiEntry(date: Date(), snapshot: SnapshotLoader.sample, pendingKeys: [])
  }

  func getSnapshot(in context: Context, completion: @escaping (QinghuiEntry) -> Void) {
    let snapshot = context.isPreview ? SnapshotLoader.sample : SnapshotLoader.load()
    completion(QinghuiEntry(
      date: Date(),
      snapshot: snapshot,
      pendingKeys: SnapshotLoader.pendingKeys()
    ))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<QinghuiEntry>) -> Void) {
    let now = Date()
    let snapshot = SnapshotLoader.load()
    let entry = QinghuiEntry(
      date: now,
      snapshot: snapshot,
      pendingKeys: SnapshotLoader.pendingKeys()
    )
    let expiration = snapshot.map {
      Date(timeIntervalSince1970: Double($0.expiresAt) / 1000)
    }
    let refresh = max(
      expiration ?? now.addingTimeInterval(1800),
      now.addingTimeInterval(60)
    )
    completion(Timeline(entries: [entry], policy: .after(refresh)))
  }
}

private func taskURL(_ task: WidgetTask, snapshot: WidgetSnapshot?) -> URL {
  var components = URLComponents()
  components.scheme = "qinghui"
  components.host = "task"
  components.path = "/\(task.taskId)"
  var query = [URLQueryItem(name: "occurrence", value: task.occurrenceDate)]
  query.append(URLQueryItem(name: "space", value: snapshot?.dataSpaceId))
  query.append(URLQueryItem(name: "generation", value: snapshot.map { String($0.writerGeneration) }))
  components.queryItems = query.filter { $0.value != nil }
  return components.url ?? URL(string: "qinghui://today")!
}

private func dayURL(_ day: WidgetWeekDay) -> URL {
  var components = URLComponents()
  components.scheme = "qinghui"
  components.host = "calendar"
  components.queryItems = [
    URLQueryItem(name: "date", value: day.isoDate),
    URLQueryItem(name: "view", value: "day"),
  ]
  return components.url ?? URL(string: "qinghui://calendar")!
}

private func quickAddURL(view: String? = nil) -> URL {
  var components = URLComponents()
  components.scheme = "qinghui"
  components.host = "quick-add"
  if let view { components.queryItems = [URLQueryItem(name: "view", value: view)] }
  return components.url ?? URL(string: "qinghui://quick-add")!
}

struct QinghuiTodayWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: QinghuiEntry

  var body: some View {
    let snapshot = entry.snapshot
    let limit = family == .systemSmall ? 3 : 4
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .top, spacing: 8) {
        VStack(alignment: .leading, spacing: 1) {
          Text(snapshot?.dateLabel ?? "清辉今日")
            .font(.headline)
            .lineLimit(1)
          if let summary = snapshot?.summaryLabel, !summary.isEmpty {
            Text(summary)
              .font(.caption2)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        Spacer(minLength: 4)
        Link(destination: quickAddURL()) {
          Image(systemName: "plus.circle.fill")
            .font(.title3)
            .foregroundStyle(Color.accentColor)
        }
      }
      if let snapshot, !snapshot.tasks.isEmpty {
        ForEach(Array(snapshot.tasks.prefix(limit).enumerated()), id: \.offset) { _, task in
          let isPending = entry.pendingKeys.contains(
            "\(task.taskId)|\(task.occurrenceDate ?? "")"
          )
          HStack(spacing: 6) {
            if #available(iOS 17.0, *), !isPending {
              Button(intent: CompleteTaskIntent(task: task, snapshot: snapshot)) {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                  .font(.caption)
                  .foregroundStyle(task.completed ? Color.accentColor : .secondary)
              }
              .buttonStyle(.plain)
            } else {
              Link(destination: taskURL(task, snapshot: snapshot)) {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                  .font(.caption)
                  .foregroundStyle(task.completed ? Color.accentColor : .secondary)
              }
            }
            Link(destination: taskURL(task, snapshot: snapshot)) {
              HStack(spacing: 6) {
                Text(task.title)
                  .font(.subheadline)
                  .foregroundStyle(.primary)
                  .lineLimit(1)
                Spacer(minLength: 4)
                Text(isPending ? "处理中" : task.timeLabel)
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }
          }
        }
      } else {
        Spacer(minLength: 4)
        Text(snapshot == nil ? "打开应用更新今日待办" : "今天没有待办")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Spacer(minLength: 4)
      }
      Spacer(minLength: 0)
    }
    .padding(14)
    .widgetURL(URL(string: "qinghui://today")!)
    .qinghuiWidgetBackground()
  }
}

@available(iOS 17.0, *)
struct CompleteTaskIntent: AppIntent {
  static var title: LocalizedStringResource = "完成清辉任务"
  static var openAppWhenRun: Bool = false

  @Parameter(title: "Command ID")
  var commandId: String
  @Parameter(title: "Task ID")
  var taskId: String
  @Parameter(title: "Occurrence Date")
  var occurrenceDate: String
  @Parameter(title: "Expected Version")
  var expectedVersion: Int
  @Parameter(title: "Definition Key")
  var definitionKey: String
  @Parameter(title: "Data Space")
  var dataSpaceId: String
  @Parameter(title: "Writer Generation")
  var writerGeneration: Int

  init(task: WidgetTask, snapshot: WidgetSnapshot) {
    commandId = UUID().uuidString.lowercased()
    taskId = task.taskId
    occurrenceDate = task.occurrenceDate ?? ""
    expectedVersion = task.version
    definitionKey = task.definitionKey
    dataSpaceId = snapshot.dataSpaceId
    writerGeneration = snapshot.writerGeneration
  }

  init() {
    commandId = UUID().uuidString.lowercased()
    taskId = ""
    occurrenceDate = ""
    expectedVersion = 0
    definitionKey = ""
    dataSpaceId = ""
    writerGeneration = 0
  }

  func perform() async throws -> some IntentResult {
    guard !taskId.isEmpty,
          let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
          ) else {
      throw CompleteTaskIntentError.unavailable
    }
    let directory = container.appendingPathComponent("QinghuiCommands", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var payload: [String: Any] = [
      "commandId": commandId,
      "type": "complete",
      "taskId": taskId,
      "expectedVersion": expectedVersion,
      "issuedAtMs": Int(Date().timeIntervalSince1970 * 1000),
      "dataSpaceId": dataSpaceId,
      "writerGeneration": writerGeneration,
    ]
    if !occurrenceDate.isEmpty {
      payload["occurrenceDate"] = occurrenceDate
    }
    if !definitionKey.isEmpty {
      payload["definitionKey"] = definitionKey
    }
    let data = try JSONSerialization.data(withJSONObject: payload)
    try data.write(
      to: directory.appendingPathComponent("\(commandId).json"),
      options: .atomic
    )
    if let defaults = UserDefaults(suiteName: appGroup) {
      var pending = defaults.dictionary(forKey: pendingKey) ?? [:]
      pending[commandId] = "\(taskId)|\(occurrenceDate)"
      defaults.set(pending, forKey: pendingKey)
    }
    WidgetCenter.shared.reloadTimelines(ofKind: "QinghuiTodayWidget")
    WidgetCenter.shared.reloadTimelines(ofKind: "QinghuiWeekWidget")
    return .result()
  }
}

@available(iOS 17.0, *)
enum CompleteTaskIntentError: Error {
  case unavailable
}

struct QinghuiWeekWidgetView: View {
  let entry: QinghuiEntry

  var body: some View {
    let days = entry.snapshot?.weekDays ?? []
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("清辉周历")
          .font(.headline)
        Spacer()
        Link(destination: quickAddURL(view: "week")) {
          Image(systemName: "plus.circle.fill")
            .font(.title3)
            .foregroundStyle(Color.accentColor)
        }
      }
      HStack(alignment: .top, spacing: 3) {
        ForEach(Array(days.prefix(5).enumerated()), id: \.offset) { index, day in
          VStack(spacing: 4) {
            Link(destination: dayURL(day)) {
              VStack(spacing: 0) {
                Text(day.dayLabel)
                  .font(.caption2)
                  .foregroundStyle(index == 0 ? Color.accentColor : .secondary)
                Text(day.dateLabel)
                  .font(.headline)
                  .foregroundStyle(.primary)
              }
            }
            ForEach(Array(day.tasks.prefix(4).enumerated()), id: \.offset) { _, task in
              let isPending = entry.pendingKeys.contains(
                "\(task.taskId)|\(task.occurrenceDate ?? "")"
              )
              Link(destination: taskURL(task, snapshot: entry.snapshot)) {
                VStack(alignment: .leading, spacing: 1) {
                  Text(task.title)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                  Text(isPending ? "处理中" : task.timeLabel)
                    .font(.system(size: 8))
                    .foregroundStyle(
                      task.overlapping == true ? Color.accentColor : .secondary
                    )
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(3)
                .background(
                  RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor.opacity(task.overlapping == true ? 0.28 : 0.14))
                )
              }
            }
            if day.totalCount > day.tasks.count {
              Link(destination: dayURL(day)) {
                Text("+\(day.totalCount - day.tasks.count)")
                  .font(.caption2)
                  .foregroundStyle(.secondary)
              }
            }
            Spacer(minLength: 0)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
      }
      .frame(maxHeight: .infinity)
    }
    .padding(12)
    .widgetURL(URL(string: "qinghui://calendar?view=week")!)
    .qinghuiWidgetBackground()
  }
}

private extension View {
  @ViewBuilder
  func qinghuiWidgetBackground() -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(for: .widget) {
        Color(.systemBackground)
      }
    } else {
      background(Color(.systemBackground))
    }
  }
}

struct QinghuiTodayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "QinghuiTodayWidget", provider: QinghuiProvider()) { entry in
      QinghuiTodayWidgetView(entry: entry)
    }
    .configurationDisplayName("清辉今日")
    .description("查看今天与逾期的待办")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct QinghuiWeekWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "QinghuiWeekWidget", provider: QinghuiProvider()) { entry in
      QinghuiWeekWidgetView(entry: entry)
    }
    .configurationDisplayName("清辉周历")
    .description("查看从今天起五天的安排")
    .supportedFamilies([.systemLarge])
  }
}

@main
struct QinghuiWidgetBundle: WidgetBundle {
  var body: some Widget {
    QinghuiTodayWidget()
    QinghuiWeekWidget()
  }
}
