import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var documentHandler: DocumentChannelHandler?
  private var surfacesHandler: NativeSurfacesHandler?
  private var pendingNotificationResponses: [(UNNotificationResponse, () -> Void)] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    documentHandler = DocumentChannelHandler(messenger: messenger)
    surfacesHandler = NativeSurfacesHandler(messenger: messenger)
    let pending = pendingNotificationResponses
    pendingNotificationResponses = []
    pending.forEach { response, completion in
      surfacesHandler?.handleNotificationResponse(response)
      completion()
    }
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if handleLaunchURL(url) { return true }
    return super.application(app, open: url, options: options)
  }

  override func application(
    _ application: UIApplication,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    completionHandler(handleShortcut(shortcutItem))
  }

  func handleLaunchURL(_ url: URL) -> Bool {
    guard let action = Self.launchAction(from: url) else { return false }
    return deliverLaunchAction(action)
  }

  func handleShortcut(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
    if shortcutItem.type == "com.qinghui.tasks.flutter.quick_add" {
      return deliverLaunchAction(["action": "quick_add"])
    }
    if shortcutItem.type == "com.qinghui.tasks.flutter.today" {
      return deliverLaunchAction(["action": "today"])
    }
    return false
  }

  private func deliverLaunchAction(_ action: [String: Any]) -> Bool {
    guard LaunchActionInbox.append(action) else { return false }
    surfacesHandler?.notifyLaunchActionAvailable()
    return true
  }

  private static func launchAction(from url: URL) -> [String: Any]? {
    guard url.scheme?.lowercased() == "qinghui" else { return nil }
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    var query: [String: String] = [:]
    for item in components?.queryItems ?? [] {
      guard query[item.name] == nil,
            let value = item.value,
            value.count <= 2000 else { continue }
      query[item.name] = value
    }
    switch url.host?.lowercased() {
    case "today":
      return ["action": "today"]
    case "quick-add", "quick_add":
      var action: [String: Any] = ["action": "quick_add"]
      if let text = query["text"] { action["text"] = text }
      if let view = query["view"], Self.allowedCalendarViews.contains(view) {
        action["view"] = view
      }
      return action
    case "calendar":
      var action: [String: Any] = ["action": "calendar"]
      if let date = query["date"] { action["date"] = date }
      if let view = query["view"], Self.allowedCalendarViews.contains(view) {
        action["view"] = view
      }
      return action
    case "task":
      let taskId = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      guard !taskId.isEmpty, taskId.count <= 200 else { return nil }
      var action: [String: Any] = ["action": "task", "taskId": taskId]
      if let occurrence = query["occurrence"] { action["occurrenceDate"] = occurrence }
      if let space = query["space"], !space.isEmpty { action["dataSpaceId"] = space }
      if let generation = query["generation"].flatMap(Int.init) {
        action["writerGeneration"] = generation
      }
      return action
    default:
      return nil
    }
  }

  private static let allowedCalendarViews: Set<String> = [
    "month", "week", "three_day", "day", "year", "agenda",
  ]

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let surfacesHandler {
      surfacesHandler.handleNotificationResponse(response)
      completionHandler()
    } else {
      pendingNotificationResponses.append((response, completionHandler))
    }
  }
}

final class DocumentChannelHandler: NSObject, UIDocumentPickerDelegate {
  private let channel: FlutterMethodChannel
  private var pendingExport: (FlutterResult, URL)?
  private var pendingImport: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "qinghui/documents", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "Handler released", details: nil))
        return
      }
      switch call.method {
      case "exportText":
        guard let arguments = call.arguments as? [String: Any],
              let name = arguments["suggestedName"] as? String,
              let content = arguments["content"] as? String else {
          result(FlutterError(code: "bad_args", message: "Missing export content", details: nil))
          return
        }
        self.exportText(name: name, content: content, result: result)
      case "pickText":
        self.pickText(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func exportText(name: String, content: String, result: @escaping FlutterResult) {
    guard pendingExport == nil, pendingImport == nil else {
      result(FlutterError(code: "busy", message: "Another file operation is active", details: nil))
      return
    }
    let safeName = URL(fileURLWithPath: name).lastPathComponent
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
    do {
      try content.write(to: url, atomically: true, encoding: .utf8)
    } catch {
      result(FlutterError(code: "write_failed", message: error.localizedDescription, details: nil))
      return
    }
    pendingExport = (result, url)
    let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    picker.delegate = self
    present(picker)
  }

  private func pickText(result: @escaping FlutterResult) {
    guard pendingExport == nil, pendingImport == nil else {
      result(FlutterError(code: "busy", message: "Another file operation is active", details: nil))
      return
    }
    pendingImport = result
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [UTType.json, UTType.plainText],
      asCopy: true
    )
    picker.delegate = self
    present(picker)
  }

  private func present(_ picker: UIDocumentPickerViewController) {
    DispatchQueue.main.async {
      guard let viewController = Self.topViewController() else {
        if let pending = self.pendingExport {
          self.pendingExport = nil
          pending.0(FlutterError(code: "unavailable", message: "No active view controller", details: nil))
        } else if let pending = self.pendingImport {
          self.pendingImport = nil
          pending(FlutterError(code: "unavailable", message: "No active view controller", details: nil))
        }
        return
      }
      viewController.present(picker, animated: true)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    if let pending = pendingExport {
      pendingExport = nil
      pending.0(urls.first?.absoluteString)
      return
    }
    guard let result = pendingImport else { return }
    pendingImport = nil
    guard let url = urls.first else {
      result(nil)
      return
    }
    let accessing = url.startAccessingSecurityScopedResource()
    defer {
      if accessing { url.stopAccessingSecurityScopedResource() }
    }
    do {
      let data = try Data(contentsOf: url)
      guard data.count <= 25 * 1024 * 1024 else {
        result(FlutterError(code: "too_large", message: "备份文件超过 25 MB", details: nil))
        return
      }
      result(String(data: data, encoding: .utf8))
    } catch {
      result(FlutterError(code: "read_failed", message: error.localizedDescription, details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    if let pending = pendingExport {
      pendingExport = nil
      pending.0(nil)
    } else if let pending = pendingImport {
      pendingImport = nil
      pending(nil)
    }
  }

  private static func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    guard var controller = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
      return nil
    }
    while let presented = controller.presentedViewController {
      controller = presented
    }
    return controller
  }
}

enum LaunchActionInbox {
  private static let sequenceKey = "qinghuiLaunchActionSequence"

  private static var directory: URL {
    let support = FileManager.default.urls(
      for: .applicationSupportDirectory,
      in: .userDomainMask
    )[0]
    return support.appendingPathComponent("qinghui_launch_actions", isDirectory: true)
  }

  static func append(_ action: [String: Any]) -> Bool {
    guard JSONSerialization.isValidJSONObject(action) else { return false }
    let next = UserDefaults.standard.integer(forKey: sequenceKey) + 1
    UserDefaults.standard.set(next, forKey: sequenceKey)
    let launchId = String(format: "%020d", next) + "-" + UUID().uuidString.lowercased()
    var payload = action
    payload["launchId"] = launchId
    guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
      return false
    }
    let target = directory.appendingPathComponent("\(launchId).json")
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: target, options: .atomic)
      return true
    } catch {
      return false
    }
  }

  static func peek() -> String? {
    let files = (try? FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: nil
    )) ?? []
    for file in files.filter({ $0.pathExtension == "json" }).sorted(by: {
      $0.lastPathComponent < $1.lastPathComponent
    }) {
      if let data = try? Data(contentsOf: file),
         let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
         object["launchId"] is String,
         let raw = String(data: data, encoding: .utf8) {
        return raw
      }
      try? FileManager.default.removeItem(at: file)
    }
    return nil
  }

  static func ack(_ launchId: String) {
    guard launchId.range(of: "^[A-Za-z0-9-]{8,80}$", options: .regularExpression) != nil else {
      return
    }
    try? FileManager.default.removeItem(
      at: directory.appendingPathComponent("\(launchId).json")
    )
  }
}

final class NativeSurfacesHandler {
  private let channel: FlutterMethodChannel
  private let commandDirectory: URL
  private static let completeAction = "QH_COMPLETE"
  private static let snoozeAction = "QH_SNOOZE"

  init(messenger: FlutterBinaryMessenger) {
    let container = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: WidgetSnapshotBridge.appGroup
    ) ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    commandDirectory = container.appendingPathComponent("QinghuiCommands", isDirectory: true)
    try? FileManager.default.createDirectory(at: commandDirectory, withIntermediateDirectories: true)
    channel = FlutterMethodChannel(name: "qinghui/native_surfaces", binaryMessenger: messenger)
    configureNotifications()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "Handler released", details: nil))
        return
      }
      switch call.method {
      case "syncReminders":
        let arguments = call.arguments as? [String: Any]
        let plan = arguments?["plan"] as? String ?? "[]"
        let taskStates = arguments?["taskStates"] as? String ?? "[]"
        let requestPermission = arguments?["requestPermission"] as? Bool ?? false
        self.syncReminders(
          plan: plan,
          taskStates: taskStates,
          requestPermission: requestPermission,
          result: result
        )
      case "consumeTaskCommands":
        result(self.readCommands())
      case "ackTaskCommand":
        if let id = (call.arguments as? [String: Any])?["commandId"] as? String {
          self.acknowledgeCommand(id)
        }
        result(nil)
      case "syncWidgetSnapshot":
        let snapshot = (call.arguments as? [String: Any])?["snapshot"] as? String
        result(snapshot.map(WidgetSnapshotBridge.save) ?? false)
      case "consumeLaunchAction":
        result(LaunchActionInbox.peek())
      case "ackLaunchAction":
        if let id = (call.arguments as? [String: Any])?["launchId"] as? String {
          LaunchActionInbox.ack(id)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func notifyLaunchActionAvailable() {
    channel.invokeMethod("launchActionAvailable", arguments: nil)
  }

  private func configureNotifications() {
    let complete = UNNotificationAction(
      identifier: Self.completeAction,
      title: "完成",
      options: []
    )
    let snooze = UNNotificationAction(
      identifier: Self.snoozeAction,
      title: "稍后 10 分钟",
      options: []
    )
    let category = UNNotificationCategory(
      identifier: "QH_TASK",
      actions: [complete, snooze],
      intentIdentifiers: [],
      options: []
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }

  private func syncReminders(
    plan: String,
    taskStates: String,
    requestPermission: Bool,
    result: @escaping FlutterResult
  ) {
    let data = Data(plan.utf8)
    guard let parsed = try? JSONSerialization.jsonObject(with: data),
          let objects = parsed as? [[String: Any]] else {
      result("{\"scheduled\":0,\"failed\":0,\"error\":\"invalid_plan\"}")
      return
    }
    let stateData = Data(taskStates.utf8)
    let rawStates = (try? JSONSerialization.jsonObject(with: stateData)) as? [[String: Any]] ?? []
    var taskStateByKey: [String: [String: Any]] = [:]
    for state in rawStates {
      guard let taskId = state["taskId"] as? String, !taskId.isEmpty else { continue }
      let occurrenceDate = state["occurrenceDate"] as? String ?? ""
      taskStateByKey["\(taskId)|\(occurrenceDate)"] = state
    }
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { requests in
      let old = requests.map(\.identifier).filter { $0.hasPrefix("qinghui.reminder.") }
      let now = Date().timeIntervalSince1970 * 1000
      let staleSnoozes = requests.filter {
        guard $0.identifier.hasPrefix("qinghui.snooze.") else { return false }
        let taskId = ($0.content.userInfo["taskId"] as? String) ?? ""
        let occurrenceDate = ($0.content.userInfo["occurrenceDate"] as? String) ?? ""
        let state = taskStateByKey["\(taskId)|\(occurrenceDate)"]
        let definitionKey = ($0.content.userInfo["definitionKey"] as? String) ?? ""
        let dataSpaceId = ($0.content.userInfo["dataSpaceId"] as? String) ?? ""
        let writerGeneration = ($0.content.userInfo["writerGeneration"] as? NSNumber)?.intValue ?? 0
        let stillValid = state != nil &&
          (state?["definitionKey"] as? String) == definitionKey &&
          (state?["dataSpaceId"] as? String) == dataSpaceId &&
          ((state?["writerGeneration"] as? NSNumber)?.intValue ?? -1) == writerGeneration
        return !stillValid
      }.map(\.identifier)

      let finish: (Bool) -> Void = { authorized in
        guard authorized else {
          center.removePendingNotificationRequests(withIdentifiers: old + staleSnoozes)
          result("{\"scheduled\":0,\"failed\":0,\"notificationsAllowed\":false}")
          return
        }
        let candidates = objects.compactMap { object -> (String, [String: Any], Double)? in
          guard let id = object["id"] as? String,
                (object["taskId"] as? String)?.isEmpty == false,
                let triggerAt = (object["triggerAtUtcMs"] as? NSNumber)?.doubleValue,
                triggerAt > now else { return nil }
          return (id, object, triggerAt)
        }.sorted { $0.2 < $1.2 }.prefix(64)
        let desired = Set(candidates.map { "qinghui.reminder.\($0.0)" })
        let obsolete = old.filter { !desired.contains($0) }
        let group = DispatchGroup()
        let lock = NSLock()
        var scheduled = 0
        var failed = 0
        for (id, object, triggerAt) in candidates {
          let content = UNMutableNotificationContent()
          content.title = object["title"] as? String ?? "清辉清单"
          content.body = object["body"] as? String ?? "点击完成或稍后提醒"
          content.sound = .default
          content.categoryIdentifier = "QH_TASK"
          content.userInfo = [
            "taskId": object["taskId"] as? String ?? "",
            "taskVersion": (object["taskVersion"] as? NSNumber)?.intValue ?? 0,
            "reminderId": id,
            "title": content.title,
            "body": content.body,
            "dataSpaceId": object["dataSpaceId"] as? String ?? "",
            "writerGeneration": (object["writerGeneration"] as? NSNumber)?.intValue ?? 0,
            "occurrenceDate": object["occurrenceDate"] as? String ?? "",
            "definitionKey": object["definitionKey"] as? String ?? "",
          ]
          let seconds = max(1, (triggerAt - now) / 1000)
          let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
          group.enter()
          center.add(
            UNNotificationRequest(
              identifier: "qinghui.reminder.\(id)",
              content: content,
              trigger: trigger
            )
          ) { error in
            lock.lock()
            if error == nil { scheduled += 1 } else { failed += 1 }
            lock.unlock()
            group.leave()
          }
        }
        group.notify(queue: .main) {
          center.removePendingNotificationRequests(withIdentifiers: obsolete + staleSnoozes)
          result(
            "{\"scheduled\":\(scheduled),\"failed\":\(failed),\"notificationsAllowed\":\(authorized)}"
          )
        }
      }
      if requestPermission {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          finish(granted)
        }
      } else {
        center.getNotificationSettings { settings in
          let allowed = settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional ||
            settings.authorizationStatus == .ephemeral
          finish(allowed)
        }
      }
    }
  }

  func handleNotificationResponse(_ response: UNNotificationResponse) {
    let info = response.notification.request.content.userInfo
    guard let taskId = info["taskId"] as? String else { return }
    let version = (info["taskVersion"] as? NSNumber)?.intValue
    let title = info["title"] as? String ?? "清辉清单"
    let dataSpaceId = info["dataSpaceId"] as? String ?? ""
    let writerGeneration = (info["writerGeneration"] as? NSNumber)?.intValue ?? 0
    let occurrenceDate = (info["occurrenceDate"] as? String)?.isEmpty == false
      ? info["occurrenceDate"] as? String
      : nil
    let definitionKey = info["definitionKey"] as? String ?? ""
    if response.actionIdentifier == Self.completeAction {
      _ = appendCommand(
        type: "complete",
        taskId: taskId,
        expectedVersion: version,
        dataSpaceId: dataSpaceId,
        writerGeneration: writerGeneration,
        occurrenceDate: occurrenceDate,
        definitionKey: definitionKey
      )
    } else if response.actionIdentifier == Self.snoozeAction {
      let saved = appendCommand(
        type: "snooze",
        taskId: taskId,
        expectedVersion: version,
        dataSpaceId: dataSpaceId,
        writerGeneration: writerGeneration,
        occurrenceDate: occurrenceDate,
        definitionKey: definitionKey
      )
      if saved {
        scheduleSnooze(
          taskId: taskId,
          version: version,
          title: title,
          dataSpaceId: dataSpaceId,
          writerGeneration: writerGeneration,
          occurrenceDate: occurrenceDate,
          definitionKey: definitionKey
        )
      }
    }
  }

  private func scheduleSnooze(
    taskId: String,
    version: Int?,
    title: String,
    dataSpaceId: String,
    writerGeneration: Int,
    occurrenceDate: String?,
    definitionKey: String
  ) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = "稍后提醒"
    content.sound = .default
    content.categoryIdentifier = "QH_TASK"
    var userInfo: [String: Any] = [
      "taskId": taskId,
      "taskVersion": version ?? 0,
      "title": title,
      "body": "稍后提醒",
      "dataSpaceId": dataSpaceId,
      "writerGeneration": writerGeneration,
    ]
    if let occurrenceDate { userInfo["occurrenceDate"] = occurrenceDate }
    if !definitionKey.isEmpty { userInfo["definitionKey"] = definitionKey }
    content.userInfo = userInfo
    let request = UNNotificationRequest(
      identifier: "qinghui.snooze.\(UUID().uuidString)",
      content: content,
      trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)
    )
    UNUserNotificationCenter.current().add(request)
  }

  private func appendCommand(
    type: String,
    taskId: String,
    expectedVersion: Int?,
    dataSpaceId: String,
    writerGeneration: Int,
    occurrenceDate: String?,
    definitionKey: String
  ) -> Bool {
    let commandId = UUID().uuidString.lowercased()
    var payload: [String: Any] = [
      "commandId": commandId,
      "type": type,
      "taskId": taskId,
      "issuedAtMs": Int(Date().timeIntervalSince1970 * 1000),
      "dataSpaceId": dataSpaceId,
      "writerGeneration": writerGeneration,
    ]
    if let expectedVersion { payload["expectedVersion"] = expectedVersion }
    if let occurrenceDate { payload["occurrenceDate"] = occurrenceDate }
    if !definitionKey.isEmpty { payload["definitionKey"] = definitionKey }
    guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return false }
    let target = commandDirectory.appendingPathComponent("\(commandId).json")
    do {
      try data.write(to: target, options: .atomic)
      return true
    } catch {
      var fallback = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]] ?? []
      fallback.append(payload)
      UserDefaults.standard.set(fallback, forKey: "qinghuiNativeCommandFallback")
      let persisted = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]]
      return persisted?.contains { ($0["commandId"] as? String) == commandId } == true
    }
  }

  private func readCommands() -> String {
    let files = (try? FileManager.default.contentsOfDirectory(
      at: commandDirectory,
      includingPropertiesForKeys: nil
    )) ?? []
    var commands: [[String: Any]] = []
    for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
      if let data = try? Data(contentsOf: file),
         let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        commands.append(object)
      }
    }
    if let fallback = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]] {
      commands.append(contentsOf: fallback)
    }
    guard let data = try? JSONSerialization.data(withJSONObject: commands),
          let result = String(data: data, encoding: .utf8) else {
      return "[]"
    }
    return result
  }

  private func acknowledgeCommand(_ id: String) {
    guard id.range(of: "^[A-Za-z0-9-]{8,80}$", options: .regularExpression) != nil else { return }
    try? FileManager.default.removeItem(at: commandDirectory.appendingPathComponent("\(id).json"))
    if let defaults = UserDefaults(suiteName: WidgetSnapshotBridge.appGroup),
       var pending = defaults.dictionary(forKey: "qinghuiWidgetPending") {
      pending.removeValue(forKey: id)
      defaults.set(pending, forKey: "qinghuiWidgetPending")
      WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotBridge.widgetKind)
      WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotBridge.weekWidgetKind)
    }
    if var fallback = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]] {
      fallback.removeAll { ($0["commandId"] as? String) == id }
      UserDefaults.standard.set(fallback, forKey: "qinghuiNativeCommandFallback")
    }
  }
}

enum WidgetSnapshotBridge {
  static let appGroup = "group.com.qinghui.tasks.flutter"
  static let activeGeneratedAtKey = "qinghuiWidgetActiveGeneratedAt"
  static let activeFileKey = "qinghuiWidgetActiveFile"
  static let widgetKind = "QinghuiTodayWidget"
  static let weekWidgetKind = "QinghuiWeekWidget"
  static let schemaVersion = 2

  static func save(_ raw: String) -> Bool {
    guard let data = raw.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          (object["version"] as? NSNumber)?.intValue == schemaVersion,
          let generatedAt = (object["generatedAt"] as? NSNumber)?.intValue,
          generatedAt > 0,
          let expiresAt = (object["expiresAt"] as? NSNumber)?.intValue,
          expiresAt > generatedAt,
          object["utcOffsetMinutes"] is NSNumber,
          let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
          ),
          let defaults = UserDefaults(suiteName: appGroup) else {
      return false
    }
    let directory = container.appendingPathComponent("WidgetSnapshots", isDirectory: true)
    let target = directory.appendingPathComponent(
      "snapshot-\(generatedAt)-\(UUID().uuidString).json"
    )
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: target, options: .atomic)
    } catch {
      return false
    }
    defaults.set(generatedAt, forKey: activeGeneratedAtKey)
    defaults.set(target.lastPathComponent, forKey: activeFileKey)
    if let files = try? FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: nil
    ) {
      for file in files where file.lastPathComponent != target.lastPathComponent {
        try? FileManager.default.removeItem(at: file)
      }
    }
    WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    WidgetCenter.shared.reloadTimelines(ofKind: weekWidgetKind)
    return true
  }
}
