import SwiftUI

struct QuickAddSheet: View {
    let destination: String
    let onQuickAdd: (String) -> Bool
    let onMore: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("记下一件要做的事", text: $title)
                    .font(.title3)
                    .submitLabel(.done)
                    .onSubmit(saveQuickly)
                Text("添加到 \(destination)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if saveFailed {
                    Text("未能保存任务，输入内容仍保留。").foregroundStyle(.red)
                }
                HStack {
                    Button("详细设置") {
                        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        onMore(value)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Spacer()
                    Button("添加", action: saveQuickly)
                        .buttonStyle(.borderedProminent)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("快速添加")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func saveQuickly() {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if onQuickAdd(value) { dismiss() }
        else { saveFailed = true }
    }
}
