import SwiftUI
import QinghuiTasksCore

struct SettingsView: View {
    let model: TaskListModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sync.autoEnabled") private var autoSyncEnabled = true
    @AppStorage("s3.endpoint") private var s3Endpoint = ""
    @AppStorage("s3.bucket") private var s3Bucket = ""
    @AppStorage("s3.objectKey") private var s3ObjectKey = "qinghui/tasks.json"
    @AppStorage("s3.region") private var s3Region = "us-east-1"
    @AppStorage("s3.accessKey") private var s3AccessKey = ""
    @State private var s3Secret = ""

    init(model: TaskListModel) {
        self.model = model
        _s3Secret = State(initialValue: KeychainCredentialStore.load(service: "com.qinghui.tasks", account: "s3-secret") ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("S3 兼容存储") {
                    TextField("Endpoint", text: $s3Endpoint)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                    TextField("Bucket", text: $s3Bucket)
                    TextField("对象路径", text: $s3ObjectKey)
                    TextField("Region", text: $s3Region)
                    TextField("Access Key ID", text: $s3AccessKey)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    SecureField("Secret Access Key", text: $s3Secret)
                    Text("密钥会保存在 iOS 钥匙串中。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Toggle("自动同步", isOn: $autoSyncEnabled)
                    Text("连接可用时同步；同步结果会在应用启动后刷新。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !model.syncStatus.isEmpty { Text(model.syncStatus).font(.caption).foregroundStyle(.secondary) }
                    Button(model.isSyncing ? "同步中…" : "立即同步") {
                        guard !model.isSyncing else { return }
                        Task {
                            saveCredentials()
                            let s3 = makeS3Configuration()
                            await model.synchronize(s3: s3)
                        }
                    }
                    .disabled(model.isSyncing)
                }
            }
            .navigationTitle("同步设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveCredentials()
                        Task { await model.syncFromSavedSettings() }
                        dismiss()
                    }
                }
            }
        }
    }

    private func makeS3Configuration() -> S3ConnectionConfig? {
        guard let endpoint = URL(string: s3Endpoint),
              !s3Bucket.isEmpty,
              !s3AccessKey.isEmpty,
              let secret = KeychainCredentialStore.load(service: "com.qinghui.tasks", account: "s3-secret"),
              !secret.isEmpty else { return nil }
        return S3ConnectionConfig(endpoint: endpoint, bucket: s3Bucket, objectKey: s3ObjectKey, region: s3Region, accessKeyId: s3AccessKey, secretAccessKey: secret)
    }

    private func saveCredentials() {
        if !s3Secret.isEmpty { try? KeychainCredentialStore.save(s3Secret, service: "com.qinghui.tasks", account: "s3-secret") }
    }
}
