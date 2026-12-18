import Foundation

enum LaunchActionInbox {
  private static let sequenceKey = "qinghuiLaunchActionSequence"
  private static let appGroup = "group.com.qinghui.tasks.flutter"

  private static var groupContainer: URL? {
    FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup
    )
  }

  private static var activeDirectory: URL? {
    if let container = groupContainer {
      return container.appendingPathComponent("qinghui_launch_actions", isDirectory: true)
    }
    let caches = FileManager.default.urls(
      for: .cachesDirectory,
      in: .userDomainMask
    ).first
    return caches?.appendingPathComponent("qinghui_launch_actions", isDirectory: true)
  }

  private static func excludeFromBackup(_ url: URL) {
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var mutableURL = url
    try? mutableURL.setResourceValues(values)
  }

  static func append(
    _ action: [String: Any],
    requireAppGroup: Bool = false
  ) -> Bool {
    guard JSONSerialization.isValidJSONObject(action) else { return false }
    let targetDirectory: URL
    let defaults: UserDefaults
    if let container = groupContainer {
      guard let suite = UserDefaults(suiteName: appGroup) else { return false }
      targetDirectory = container.appendingPathComponent(
        "qinghui_launch_actions",
        isDirectory: true
      )
      defaults = suite
    } else {
      if requireAppGroup { return false }
      guard let caches = FileManager.default.urls(
        for: .cachesDirectory,
        in: .userDomainMask
      ).first else {
        return false
      }
      targetDirectory = caches.appendingPathComponent(
        "qinghui_launch_actions",
        isDirectory: true
      )
      defaults = .standard
    }
    let next = defaults.integer(forKey: sequenceKey) + 1
    defaults.set(next, forKey: sequenceKey)
    let launchId = String(format: "%020d", next) + "-" + UUID().uuidString.lowercased()
    var payload = action
    payload["launchId"] = launchId
    guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
      return false
    }
    let target = targetDirectory.appendingPathComponent("\(launchId).json")
    do {
      try FileManager.default.createDirectory(
        at: targetDirectory,
        withIntermediateDirectories: true
      )
      excludeFromBackup(targetDirectory)
      try data.write(to: target, options: .atomic)
      return true
    } catch {
      return false
    }
  }

  static func peek() -> String? {
    guard let directory = activeDirectory else { return nil }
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
    guard let directory = activeDirectory else { return }
    try? FileManager.default.removeItem(
      at: directory.appendingPathComponent("\(launchId).json")
    )
  }
}
