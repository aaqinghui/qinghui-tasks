import SwiftUI
import QinghuiTasksCore

struct TaskEditorView: View {
    let categories: [TaskCategory]
    let projects: [TaskProject]
    let isExisting: Bool
    let onSave: (QinghuiTask) -> Void
    let onDelete: (QinghuiTask) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: QinghuiTask
    @State private var checklistInput = ""
    @State private var reminderTime = Date.now
    @State private var hasReminder = false
    @State private var repeatsDaily = false
    @State private var showDeleteConfirmation = false

    init(task: QinghuiTask, isExisting: Bool, categories: [TaskCategory], projects: [TaskProject], onSave: @escaping (QinghuiTask) -> Void, onDelete: @escaping (QinghuiTask) -> Void) {
        self.categories = categories
        self.projects = projects
        self.isExisting = isExisting
        self.onSave = onSave
        self.onDelete = onDelete
        _draft = State(initialValue: task)
        _hasReminder = State(initialValue: !task.reminderTimesJson.isEmpty)
        _repeatsDaily = State(initialValue: (try? JSONSerialization.jsonObject(with: Data(task.repeatJson.utf8)) as? [String: Any])?["enabled"] as? Bool ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("任务") {
                    TextField("任务名称", text: $draft.title)
                    TextField("备注", text: $draft.note, axis: .vertical).lineLimit(2...5)
                    TextField("网页链接", text: $draft.url)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                    Picker("优先级", selection: $draft.priority) {
                        Text("无").tag("none")
                        Text("低").tag("low")
                        Text("中").tag("medium")
                        Text("高").tag("high")
                    }
                }

                Section("日期与提醒") {
                    Toggle("设置日期", isOn: Binding(
                        get: { !draft.dueDate.isEmpty },
                        set: { draft.dueDate = $0 ? (draft.dueDate.isEmpty ? TaskListModel.dateString(.now) : draft.dueDate) : "" }
                    ))
                    if !draft.dueDate.isEmpty {
                        DatePicker("日期", selection: dateBinding(for: \QinghuiTask.dueDate), displayedComponents: .date)
                    }
                    Toggle("提醒", isOn: $hasReminder)
                    if hasReminder {
                        DatePicker("提醒时间", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    }
                    Toggle("每天重复", isOn: $repeatsDaily)
                }

                Section("清单与分类") {
                    Picker("项目清单", selection: $draft.projectId) {
                        ForEach(projects.filter { !$0.archived }) { project in Text(project.name).tag(project.id) }
                    }
                    Picker("分类", selection: $draft.categoryId) {
                        ForEach(categories) { category in Text(category.name).tag(category.id) }
                    }
                    ForEach(projects.first(where: { $0.id == draft.projectId })?.tags ?? []) { tag in
                        Toggle("#\(tag.name)", isOn: Binding(
                            get: { draft.tagIds.contains(tag.id) },
                            set: { checked in
                                if checked { draft.tagIds = (draft.tagIds + [tag.id]).uniqued() }
                                else { draft.tagIds.removeAll { $0 == tag.id } }
                            }
                        ))
                    }
                }

                Section("检查清单") {
                    ForEach(draft.checklistItems.indices, id: \.self) { index in
                        HStack {
                            Toggle(draft.checklistItems[index].title, isOn: Binding(
                                get: { draft.checklistItems[index].completed },
                                set: { draft.checklistItems[index].completed = $0 }
                            ))
                        }
                    }
                    .onDelete { indexes in draft.checklistItems.remove(atOffsets: indexes) }
                    HStack {
                        TextField("添加检查项", text: $checklistInput)
                        Button {
                            let value = checklistInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !value.isEmpty else { return }
                            draft.checklistItems.append(ChecklistItem(title: value))
                            checklistInput = ""
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .disabled(checklistInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if isExisting {
                    Section {
                        Button("删除任务", role: .destructive) { showDeleteConfirmation = true }
                    }
                }
            }
            .navigationTitle(draft.title.isEmpty ? "新建任务" : "编辑任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        updateSerializedFields()
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("删除这个任务？", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                Button("删除任务", role: .destructive) { onDelete(draft); dismiss() }
            }
        }
    }

    private func dateBinding(for keyPath: WritableKeyPath<QinghuiTask, String>) -> Binding<Date> {
        Binding(
            get: { Self.parseDate(draft[keyPath: keyPath]) ?? .now },
            set: { draft[keyPath: keyPath] = TaskListModel.dateString($0) }
        )
    }

    private func updateSerializedFields() {
        let checklist = draft.checklistItems.map { ["id": $0.id, "title": $0.title, "completed": $0.completed] as [String: Any] }
        if let data = try? JSONSerialization.data(withJSONObject: checklist) { draft.checklistItemsJson = String(decoding: data, as: UTF8.self) }
        draft.tagIdsJson = QinghuiTask.encodeJSON(draft.tagIds)
        if hasReminder {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "HH:mm"
            draft.reminderTimesJson = QinghuiTask.encodeJSON([formatter.string(from: reminderTime)])
        } else { draft.reminderTimesJson = "" }
        if repeatsDaily {
            let repeatObject: [String: Any] = ["enabled": true, "type": "daily", "interval": 1, "endType": "never"]
            if let data = try? JSONSerialization.data(withJSONObject: repeatObject) { draft.repeatJson = String(decoding: data, as: UTF8.self) }
        } else { draft.repeatJson = "" }
    }

    private static func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] { var seen = Set<Element>(); return filter { seen.insert($0).inserted } }
}
