import SwiftUI
import QinghuiTasksCore

struct NewProjectSheet: View {
    let folders: [ProjectFolder]
    let onCreate: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var folderId = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("清单名称", text: $name)
                Picker("文件夹", selection: $folderId) {
                    Text("未分组").tag("")
                    ForEach(folders) { folder in Text(folder.name).tag(folder.id) }
                }
            }
            .navigationTitle("新建清单")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        onCreate(value, folderId)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct NewCategorySheet: View {
    let onCreate: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = "#27AE60"
    private let colors = ["#E26D68", "#E3A645", "#5479D4", "#61B69E", "#8A6FD1", "#27AE60"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("分类名称", text: $name)
                Picker("颜色", selection: $color) {
                    ForEach(colors, id: \.self) { option in Text(option).tag(option) }
                }
            }
            .navigationTitle("新建分类")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        onCreate(value, color)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
