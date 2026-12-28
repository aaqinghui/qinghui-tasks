import EventKit
import Flutter
import Security
import UIKit
import UniformTypeIdentifiers
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var calendarHandler: ReadCalendarChannel?
  private var documentHandler: DocumentChannelHandler?
  private var surfacesHandler: NativeSurfacesHandler?
  private var credentialChannel: AgentCredentialChannel?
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
    calendarHandler = ReadCalendarChannel(messenger: messenger)
    documentHandler = DocumentChannelHandler(messenger: messenger)
    surfacesHandler = NativeSurfacesHandler(messenger: messenger)
    credentialChannel = AgentCredentialChannel(messenger: messenger)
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
      if let view = query["view"]?.lowercased(), Self.allowedCalendarViews.contains(view) {
        action["view"] = view
      }
      return action
    case "calendar":
      var action: [String: Any] = ["action": "calendar"]
      if let date = query["date"], Self.isValidIsoDate(date) {
        action["date"] = date
      }
      if let view = query["view"]?.lowercased(), Self.allowedCalendarViews.contains(view) {
        action["view"] = view
      }
      return action
    case "task":
      let taskId = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      guard Self.isValidTaskId(taskId) else { return nil }
      var action: [String: Any] = ["action": "task", "taskId": taskId]
      if let occurrence = query["occurrence"], Self.isValidIsoDate(occurrence) {
        action["occurrenceDate"] = occurrence
      }
      if let space = query["space"], !space.isEmpty, space.count <= 200 {
        action["dataSpaceId"] = space
      }
      if let generation = query["generation"].flatMap(Int.init), generation >= 0 {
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

  private static func isValidTaskId(_ value: String) -> Bool {
    guard !value.isEmpty, value.count <= 200 else { return false }
    return value.rangeOfCharacter(
      from: CharacterSet.whitespacesAndNewlines.union(
        CharacterSet(charactersIn: "/\\")
      )
    ) == nil
  }

  private static func isValidIsoDate(_ value: String) -> Bool {
    guard value.range(
      of: "^\\d{4}-\\d{2}-\\d{2}$",
      options: .regularExpression
    ) != nil else {
      return false
    }
    let parts = value.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3,
          let year = Int(parts[0]),
          let month = Int(parts[1]),
          let day = Int(parts[2]) else {
      return false
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.current
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    guard let date = calendar.date(from: components) else { return false }
    let normalized = calendar.dateComponents([.year, .month, .day], from: date)
    return normalized.year == year && normalized.month == month && normalized.day == day
  }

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

private final class AgentCredentialChannel {
  private let channel: FlutterMethodChannel
  private let service = "com.qinghui.tasks.flutter.agent"

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "qinghui/agent_credentials",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "Credential bridge is unavailable", details: nil))
        return
      }
      let arguments = call.arguments as? [String: Any]
      let key = (arguments?["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      guard !key.isEmpty, key.count <= 128 else {
        result(FlutterError(code: "bad_key", message: "Invalid credential key", details: nil))
        return
      }
      do {
        switch call.method {
        case "read":
          result(try self.read(key))
        case "write":
          let value = arguments?["value"] as? String ?? ""
          try self.write(key, value: value)
          result(nil)
        case "delete":
          try self.delete(key)
          result(nil)
        default:
          result(FlutterError(code: "unsupported", message: "Unsupported credential operation", details: nil))
        }
      } catch {
        result(FlutterError(code: "credential_error", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func query(_ key: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
  }

  private func read(_ key: String) throws -> String? {
    var query = query(key)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound {
      return nil
    }
    guard status == errSecSuccess, let data = item as? Data else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
    return String(data: data, encoding: .utf8)
  }

  private func write(_ key: String, value: String) throws {
    guard value.utf8.count <= 16 * 1024 else {
      throw NSError(
        domain: NSOSStatusErrorDomain,
        code: Int(errSecParam),
        userInfo: [NSLocalizedDescriptionKey: "Credential is too large"]
      )
    }
    let data = Data(value.utf8)
    let query = query(key)
    let update = [kSecValueData as String: data]
    let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
    if status == errSecItemNotFound {
      var add = query
      add[kSecValueData as String] = data
      add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      let added = SecItemAdd(add as CFDictionary, nil)
      guard added == errSecSuccess else {
        throw NSError(domain: NSOSStatusErrorDomain, code: Int(added))
      }
    } else if status != errSecSuccess {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }

  private func delete(_ key: String) throws {
    let status = SecItemDelete(query(key) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }
}

// A private, disposable export directory avoids retaining plaintext copies
// after the system picker closes. Import reads at most limit + 1 bytes.
enum TransferDocuments {
  static let limit = 25 * 1024 * 1024
  static let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("qinghui-transfer", isDirectory: true)

  enum ReadFailure: Error { case tooLarge, invalidEncoding, unreadable }

  static func cleanup() {
    try? FileManager.default.removeItem(at: directory)
  }

  static func read(_ url: URL) throws -> String {
    if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > limit {
      throw ReadFailure.tooLarge
    }
    guard let input = InputStream(url: url) else { throw ReadFailure.unreadable }
    input.open()
    defer { input.close() }
    var data = Data()
    var chunk = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
      let available = min(chunk.count, limit + 1 - data.count)
      let n = input.read(&chunk, maxLength: available)
      if n < 0 { throw ReadFailure.unreadable }
      if n == 0 { break }
      if data.count + n > limit { throw ReadFailure.tooLarge }
      data.append(contentsOf: chunk.prefix(n))
    }
    guard let decoded = String(data: data, encoding: .utf8) else { throw ReadFailure.invalidEncoding }
    return decoded
  }
}

final class DocumentChannelHandler: NSObject, UIDocumentPickerDelegate {
  private let channel: FlutterMethodChannel
  private var pendingExport: (FlutterResult, URL)?
  private var pendingImport: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "qinghui/documents", binaryMessenger: messenger)
    super.init()
    TransferDocuments.cleanup()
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
    guard safeName != ".", safeName != "..", !safeName.isEmpty, content.utf8.count <= TransferDocuments.limit else {
      result(FlutterError(code: "too_large", message: "文件名无效或文件超过 25 MiB", details: nil))
      return
    }
    let url = TransferDocuments.directory.appendingPathComponent(safeName)
    do {
      try FileManager.default.createDirectory(at: TransferDocuments.directory, withIntermediateDirectories: true)
      try content.write(to: url, atomically: true, encoding: .utf8)
    } catch {
      TransferDocuments.cleanup()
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
      forOpeningContentTypes: [UTType.json, UTType.plainText, UTType.commaSeparatedText, UTType(filenameExtension: "ics") ?? .data],
      asCopy: false
    )
    picker.delegate = self
    present(picker)
  }

  private func present(_ picker: UIDocumentPickerViewController) {
    DispatchQueue.main.async {
      guard let viewController = Self.topViewController() else {
        if let pending = self.pendingExport {
          self.pendingExport = nil
          TransferDocuments.cleanup()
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
      TransferDocuments.cleanup()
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
      result(try TransferDocuments.read(url))
    } catch TransferDocuments.ReadFailure.tooLarge {
      result(FlutterError(code: "too_large", message: "文件超过 25 MiB", details: nil))
    } catch TransferDocuments.ReadFailure.invalidEncoding {
      result(FlutterError(code: "invalid_utf8", message: "请将文件另存为 UTF-8 后重试", details: nil))
    } catch {
      result(FlutterError(code: "read_failed", message: error.localizedDescription, details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    if let pending = pendingExport {
      pendingExport = nil
      TransferDocuments.cleanup()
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
      case "supportsHabitReminders":
        result(true)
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
      case "systemTimezone":
        result(TimeZone.current.identifier)
      case "ackLaunchAction":
        if let id = (call.arguments as? [String: Any])?["launchId"] as? String {
          LaunchActionInbox.ack(id)
        }
        result(nil)
      case "openUrl":
        guard
          let raw = (call.arguments as? [String: Any])?["url"] as? String,
          let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
          let scheme = url.scheme?.lowercased(),
          (
            ((scheme == "http" || scheme == "https") && !(url.host ?? "").isEmpty)
            || (scheme == "mailto" && url.path.contains("@"))
          )
        else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { opened in
          result(opened)
        }
      case "systemAccentColor":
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
        let ranked = objects.compactMap { object -> (String, [String: Any], Double)? in
          guard let id = object["id"] as? String,
                ((object["taskId"] as? String)?.isEmpty == false ||
                 (object["habitId"] as? String)?.isEmpty == false),
                let triggerAt = (object["triggerAtUtcMs"] as? NSNumber)?.doubleValue,
                triggerAt > now else { return nil }
          return (id, object, triggerAt)
        }.sorted { a, b in
          let left = a.1["habitId"] != nil, right = b.1["habitId"] != nil
          if left != right { return !left }
          return a.2 == b.2 ? a.0 < b.0 : a.2 < b.2
        }
        // Snoozes and other notification types already occupy system slots.
        // Re-read after cancellation: a submitted removal is not confirmation.
        let stale = Set(staleSnoozes)
        let occupied = requests.filter {
          !$0.identifier.hasPrefix("qinghui.reminder.") && !stale.contains($0.identifier)
        }.count
        let desired = Set(ranked.prefix(authorized ? max(0, 64 - occupied) : 0)
          .map { "qinghui.reminder.\($0.0)" })
        let obsolete = old.filter { !desired.contains($0) } + staleSnoozes
        if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: obsolete) }
        center.getPendingNotificationRequests { remaining in
          let installed = Set(remaining.map(\.identifier))
          let used = installed.subtracting(desired).count
          let candidates = ranked.prefix(authorized ? max(0, 64 - used) : 0)
          let deferred = ranked.dropFirst(candidates.count)
          let secondPass = desired.subtracting(candidates.map { "qinghui.reminder.\($0.0)" })
            .intersection(installed)
          if !secondPass.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: Array(secondPass))
          }
          let group = DispatchGroup()
          let lock = NSLock()
          var receipts = [[String: Any]]()
          var failed = 0
          for (id, object, triggerAt) in candidates {
            let identifier = "qinghui.reminder.\(id)"
            if let prior = remaining.first(where: { $0.identifier == identifier }),
               let previous = prior.content.userInfo["triggerAtUtcMs"] as? NSNumber,
               previous.doubleValue == triggerAt,
               prior.content.userInfo["definitionKey"] as? String == object["definitionKey"] as? String,
               prior.content.userInfo["dataSpaceId"] as? String == object["dataSpaceId"] as? String,
               prior.content.userInfo["writerGeneration"] as? NSNumber == object["writerGeneration"] as? NSNumber {
              lock.lock()
              receipts.append(["logicalId": id, "bindingId": identifier, "result": "retained"])
              lock.unlock()
              continue
            }
            let content = UNMutableNotificationContent()
            content.title = object["title"] as? String ?? "清辉清单"
            content.body = object["body"] as? String ?? ""
            content.sound = .default
            var info = object
            info["reminderId"] = id
            if object["habitId"] == nil { content.categoryIdentifier = "QH_TASK" }
            content.userInfo = info
            let trigger = UNTimeIntervalNotificationTrigger(
              timeInterval: max(1, (triggerAt - now) / 1000), repeats: false)
            group.enter()
            center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)) { error in
              lock.lock()
              if error != nil { failed += 1 }
              receipts.append(["logicalId": id, "bindingId": identifier,
                               "result": error == nil ? "scheduled" : "scheduleFailed"])
              lock.unlock()
              group.leave()
            }
          }
          group.notify(queue: .main) {
            center.getPendingNotificationRequests { verified in
              let nowBound = Set(verified.map(\.identifier))
              let removed = Set(obsolete).union(secondPass)
              let uncancelled = removed.intersection(nowBound)
              for key in removed {
                receipts.append(["bindingId": key, "logicalId": key,
                                 "result": uncancelled.contains(key) ? "cancelFailed" : "cancelled"])
              }
              for item in deferred {
                receipts.append(["logicalId": item.0, "result": authorized ? "deferred" : "denied"])
              }
              let missing = candidates.filter { !nowBound.contains("qinghui.reminder.\($0.0)") }.count
              var report: [String: Any] = [
                "notificationsAllowed": authorized, "receipts": receipts,
                "scheduled": candidates.count - missing, "failed": max(failed, missing),
                "cancelFailed": uncancelled.count, "deferred": authorized ? deferred.count : 0
              ]
              if let time = deferred.map({ $0.2 }).min() { report["firstDeferredAt"] = Int64(time) }
              let data = try? JSONSerialization.data(withJSONObject: report)
              let json = data.flatMap { String(data: $0, encoding: .utf8) }
              DispatchQueue.main.async { result(json ?? "{\"failed\":1}") }
            }
          }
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
    if let habit = info["habitId"] as? String, !habit.isEmpty {
      let payload: [String: Any] = [
        "action": "habit", "habitId": habit,
        "occurrenceDate": info["occurrenceDate"] as? String ?? "",
        "definitionKey": info["definitionKey"] as? String ?? "",
        "dataSpaceId": info["dataSpaceId"] as? String ?? "",
        "writerGeneration": info["writerGeneration"] as? NSNumber ?? 0
      ]
      if LaunchActionInbox.append(payload) {
        DispatchQueue.main.async { self.notifyLaunchActionAvailable() }
      }
      return
    }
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
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { all in
      if all.count >= 64 {
        let removable = all.filter { $0.identifier.hasPrefix("qinghui.reminder.") }
        let latest = removable.sorted { a,b in
          let ah = a.content.userInfo["habitId"] != nil, bh = b.content.userInfo["habitId"] != nil
          if ah != bh { return ah }
          return (a.content.userInfo["triggerAtUtcMs"] as? NSNumber)?.doubleValue ?? 0 >
            ((b.content.userInfo["triggerAtUtcMs"] as? NSNumber)?.doubleValue ?? 0)
        }
        guard let item = latest.first else { return }
        center.removePendingNotificationRequests(withIdentifiers: [item.identifier])
      }
      center.add(request)
    }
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

// EventKit requires full access to read existing meetings on iOS 17+.
// All operations here are read-only and constrained to selected calendars.
private final class ReadCalendarChannel {
  private let store = EKEventStore()
  private let channel: FlutterMethodChannel

  private var allowed: Bool {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) { return status == .fullAccess }
    return status == .authorized
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "qinghui/device_calendars", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(false); return }
      if call.method == "allowed" { result(self.allowed); return }
      if call.method == "request" {
        let done: EKEventStoreRequestAccessCompletionHandler = { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
        if #available(iOS 17.0, *) {
          self.store.requestFullAccessToEvents(completion: done)
        } else {
          self.store.requestAccess(to: .event, completion: done)
        }
        return
      }
      guard self.allowed else { result(FlutterError(code: "denied", message: "未授权读取日历", details: nil)); return }
      let calendars = self.store.calendars(for: .event)
      if call.method == "list" {
        result(calendars.map { ["id": $0.calendarIdentifier, "name": $0.title, "account": $0.source.title] })
        return
      }
      guard call.method == "events", let args = call.arguments as? [String: Any],
        let ids = args["ids"] as? [String], let from = args["from"] as? NSNumber,
        let to = args["to"] as? NSNumber else { result(FlutterMethodNotImplemented); return }
      let chosen = calendars.filter { ids.contains($0.calendarIdentifier) }
      guard !chosen.isEmpty else { result([]); return }
      let filter = self.store.predicateForEvents(withStart: Date(timeIntervalSince1970: from.doubleValue / 1000),
        end: Date(timeIntervalSince1970: to.doubleValue / 1000), calendars: chosen)
      let events = self.store.events(matching: filter).filter { $0.status != .canceled }
      guard events.count <= 5000 else { result(FlutterError(code: "limit", message: "请缩小日历范围", details: nil)); return }
      let rows: [[String: Any]] = events.map { event in
        func millis(_ instant: Date) -> Int64 {
          var value = instant
          if event.isAllDay {
            let local = Calendar(identifier: .gregorian)
            var utc = local
            utc.timeZone = TimeZone(secondsFromGMT: 0)!
            value = utc.date(from: local.dateComponents([.year, .month, .day], from: instant)) ?? instant
          }
          return Int64(value.timeIntervalSince1970 * 1000)
        }
        return ["calendar": event.calendar.calendarIdentifier, "id": event.calendarItemIdentifier,
          "title": event.title ?? "", "note": event.notes ?? "", "location": event.location ?? "",
          "allDay": event.isAllDay, "start": millis(event.startDate), "end": millis(event.endDate)]
      }
      result(self.allowed ? rows : [])
    }
  }
}
