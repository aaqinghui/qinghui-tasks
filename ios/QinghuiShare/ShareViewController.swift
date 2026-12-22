import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
  private let previewLabel = UILabel()
  private let statusLabel = UILabel()
  private let saveButton = UIButton(type: .system)
  private let cancelButton = UIButton(type: .system)
  private var sharedText = ""
  private var didLoad = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    preferredContentSize = CGSize(width: 360, height: 280)

    let titleLabel = UILabel()
    titleLabel.text = "添加到清辉清单"
    titleLabel.font = .preferredFont(forTextStyle: .headline)
    titleLabel.adjustsFontForContentSizeCategory = true
    titleLabel.numberOfLines = 0

    previewLabel.font = .preferredFont(forTextStyle: .body)
    previewLabel.adjustsFontForContentSizeCategory = true
    previewLabel.textColor = .label
    previewLabel.numberOfLines = 4
    previewLabel.lineBreakMode = .byTruncatingTail
    previewLabel.backgroundColor = .secondarySystemBackground
    previewLabel.layer.cornerRadius = 10
    previewLabel.layer.masksToBounds = true
    previewLabel.textAlignment = .natural

    statusLabel.font = .preferredFont(forTextStyle: .footnote)
    statusLabel.adjustsFontForContentSizeCategory = true
    statusLabel.textColor = .secondaryLabel
    statusLabel.numberOfLines = 0
    statusLabel.text = "正在读取分享内容…"

    let hintLabel = UILabel()
    hintLabel.font = .preferredFont(forTextStyle: .footnote)
    hintLabel.adjustsFontForContentSizeCategory = true
    hintLabel.textColor = .secondaryLabel
    hintLabel.numberOfLines = 0
    hintLabel.text = "分享内容会载入快速录入，不会在后台直接创建任务。打开清辉清单后继续。"

    saveButton.setTitle("保存并稍后打开", for: .normal)
    saveButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
    saveButton.titleLabel?.adjustsFontForContentSizeCategory = true
    saveButton.isEnabled = false
    saveButton.addTarget(self, action: #selector(saveSharedText), for: .touchUpInside)

    cancelButton.setTitle("取消", for: .normal)
    cancelButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
    cancelButton.titleLabel?.adjustsFontForContentSizeCategory = true
    cancelButton.addTarget(self, action: #selector(cancelShare), for: .touchUpInside)

    let buttonRow = UIStackView(arrangedSubviews: [cancelButton, saveButton])
    buttonRow.axis = .horizontal
    buttonRow.spacing = 12
    buttonRow.distribution = .fillEqually

    let stack = UIStackView(
      arrangedSubviews: [
        titleLabel,
        previewLabel,
        statusLabel,
        hintLabel,
        buttonRow,
      ]
    )
    stack.axis = .vertical
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
      stack.bottomAnchor.constraint(
        lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor,
        constant: -16
      ),
      previewLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !didLoad else { return }
    didLoad = true
    loadSharedContent()
  }

  private func loadSharedContent() {
    guard let items = extensionContext?.inputItems as? [NSExtensionItem],
          !items.isEmpty else {
      applyLoadedText([])
      return
    }
    let lock = NSLock()
    var candidates: [String] = []
    let appendCandidate: (String) -> Void = { raw in
      let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !value.isEmpty, value.count <= 4000 else { return }
      lock.lock()
      if !candidates.contains(value) {
        candidates.append(value)
      }
      lock.unlock()
    }

    let group = DispatchGroup()
    var providerCount = 0
    for item in items {
      if let attributed = item.attributedContentText?.string {
        appendCandidate(attributed)
      }
      for provider in item.attachments ?? [] {
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
          providerCount += 1
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) {
            value, _ in
            if let url = value as? URL {
              appendCandidate(url.absoluteString)
            } else if let url = value as? NSURL, let raw = url.absoluteString {
              appendCandidate(raw)
            } else if let text = value as? String {
              appendCandidate(text)
            }
            group.leave()
          }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
          providerCount += 1
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) {
            value, _ in
            if let text = value as? String {
              appendCandidate(text)
            } else if let attributed = value as? NSAttributedString {
              appendCandidate(attributed.string)
            } else if let data = value as? Data,
                      let text = String(data: data, encoding: .utf8) {
              appendCandidate(text)
            }
            group.leave()
          }
        }
      }
    }

    if providerCount == 0 {
      applyLoadedText(candidates)
      return
    }
    group.notify(queue: .main) { [weak self] in
      self?.applyLoadedText(candidates)
    }
  }

  private func applyLoadedText(_ candidates: [String]) {
    let preferred = candidates.first { value in
      guard !value.contains("\n"), let url = URL(string: value) else { return false }
      let scheme = url.scheme?.lowercased()
      return scheme == "http" || scheme == "https" || scheme == "webcal"
    }
    sharedText = preferred ?? candidates.first ?? ""
    if sharedText.isEmpty {
      previewLabel.text = "未读取到文本或链接"
      statusLabel.text = "可返回原应用复制内容后重试。"
      saveButton.isEnabled = false
      return
    }
    let preview = sharedText.count > 500
      ? String(sharedText.prefix(500)) + "…"
      : sharedText
    previewLabel.text = "  \(preview)  "
    statusLabel.text = "已准备好，保存后打开清辉清单继续。"
    saveButton.isEnabled = true
  }

  @objc private func saveSharedText() {
    let value = sharedText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return }
    guard LaunchActionInbox.append(
      ["action": "quick_add", "text": value],
      requireAppGroup: true
    ) else {
      statusLabel.text = "无法访问清晖清单共享存储，请检查 App Group 配置后重试。"
      statusLabel.textColor = .systemRed
      return
    }
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }

  @objc private func cancelShare() {
    extensionContext?.cancelRequest(
      withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
    )
  }
}
