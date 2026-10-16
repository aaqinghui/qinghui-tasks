import SwiftUI

struct QuickAddSheet: View {
    let destination: String
    let onQuickAdd: (String) -> Void
    let onMore: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""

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
                HStack {
                    Button("详细设置") {
                        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        onMore(value)
                        dismiss()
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
        onQuickAdd(value)
        dismiss()
    }
}
