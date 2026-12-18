import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications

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

final class NativeSurfacesHandler {
  private let channel: FlutterMethodChannel
  private let commandDirectory: URL
  private static let completeAction = "QH_COMPLETE"
  private static let snoozeAction = "QH_SNOOZE"

  init(messenger: FlutterBinaryMessenger) {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    commandDirectory = support.appendingPathComponent("qinghui_native_commands", isDirectory: true)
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
        let requestPermission = arguments?["requestPermission"] as? Bool ?? false
        self.syncReminders(plan: plan, requestPermission: requestPermission, result: result)
      case "consumeTaskCommands":
        result(self.readCommands())
      case "ackTaskCommand":
        if let id = (call.arguments as? [String: Any])?["commandId"] as? String {
          self.acknowledgeCommand(id)
        }
        result(nil)
      case "syncWidgetSnapshot":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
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

  private func syncReminders(plan: String, requestPermission: Bool, result: @escaping FlutterResult) {
    let data = Data(plan.utf8)
    let objects = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { requests in
      let old = requests.map(\.identifier).filter { $0.hasPrefix("qinghui.reminder.") }
      center.removePendingNotificationRequests(withIdentifiers: old)
      let now = Date().timeIntervalSince1970 * 1000
      let activeTaskIds = Set(objects.compactMap { $0["taskId"] as? String })
      let staleSnoozes = requests.filter {
        $0.identifier.hasPrefix("qinghui.snooze.") &&
          !activeTaskIds.contains(($0.content.userInfo["taskId"] as? String) ?? "")
      }.map(\.identifier)
      center.removePendingNotificationRequests(withIdentifiers: staleSnoozes)

      let finish: (Bool) -> Void = { authorized in
        let candidates = objects.compactMap { object -> (String, [String: Any], Double)? in
          guard let id = object["id"] as? String,
                (object["taskId"] as? String)?.isEmpty == false,
                let triggerAt = (object["triggerAtUtcMs"] as? NSNumber)?.doubleValue,
                triggerAt > now else { return nil }
          return (id, object, triggerAt)
        }.sorted { $0.2 < $1.2 }.prefix(64)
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
            settings.authorizationStatus == .provisional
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
    if response.actionIdentifier == Self.completeAction {
      _ = appendCommand(
        type: "complete",
        taskId: taskId,
        expectedVersion: version,
        dataSpaceId: dataSpaceId,
        writerGeneration: writerGeneration
      )
    } else if response.actionIdentifier == Self.snoozeAction {
      let saved = appendCommand(
        type: "snooze",
        taskId: taskId,
        expectedVersion: version,
        dataSpaceId: dataSpaceId,
        writerGeneration: writerGeneration
      )
      if saved {
        scheduleSnooze(
          taskId: taskId,
          version: version,
          title: title,
          dataSpaceId: dataSpaceId,
          writerGeneration: writerGeneration
        )
      }
    }
  }

  private func scheduleSnooze(
    taskId: String,
    version: Int?,
    title: String,
    dataSpaceId: String,
    writerGeneration: Int
  ) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = "稍后提醒"
    content.sound = .default
    content.categoryIdentifier = "QH_TASK"
    content.userInfo = [
      "taskId": taskId,
      "taskVersion": version ?? 0,
      "title": title,
      "body": "稍后提醒",
      "dataSpaceId": dataSpaceId,
      "writerGeneration": writerGeneration,
    ]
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
    writerGeneration: Int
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
    guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return false }
    let target = commandDirectory.appendingPathComponent("\(commandId).json")
    do {
      try data.write(to: target, options: .atomic)
      return true
    } catch {
      var fallback = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]] ?? []
      fallback.append(payload)
      UserDefaults.standard.set(fallback, forKey: "qinghuiNativeCommandFallback")
      return true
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
    if var fallback = UserDefaults.standard.array(forKey: "qinghuiNativeCommandFallback") as? [[String: Any]] {
      fallback.removeAll { ($0["commandId"] as? String) == id }
      UserDefaults.standard.set(fallback, forKey: "qinghuiNativeCommandFallback")
    }
  }
}
