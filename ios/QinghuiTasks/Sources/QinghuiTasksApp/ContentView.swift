import SwiftUI
import QinghuiTasksCore

struct ContentView: View {
    @Environment(TaskListModel.self) private var model
    @State private var tab: TaskTab = .today
    @State private var selectedDate = Date.now
    @State private var selectedProjectId = "全部"
    @State private var selectedCategoryId = "全部"
    @State private var selectedTagId = "全部"
    @State private var searchText = ""
    @State private var quickAddPresented = false
    @State private var newProjectPresented = false
    @State private var newCategoryPresented = false
    @State private var editorTask: QinghuiTask?
    @State private var editorPresented = false
    @State private var settingsPresented = false

    var body: some View {
        TabView(selection: $tab) {
            taskList(.inbox)
                .tabItem { Label("收件箱", systemImage: "tray") }
                .tag(TaskTab.inbox)
            taskList(.today)
                .tabItem { Label("今天", systemImage: "sun.max") }
                .tag(TaskTab.today)
            taskList(.upcoming)
                .tabItem { Label("未来", systemImage: "calendar") }
                .tag(TaskTab.upcoming)
            taskList(.lists)
                .tabItem { Label("清单", systemImage: "list.bullet") }
                .tag(TaskTab.lists)
        }
        .task { await model.syncFromSavedSettings() }
        .alert("发生错误", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(isPresented: $quickAddPresented) {
            QuickAddSheet(
                destination: quickAddDestination,
                onQuickAdd: { title in
                    model.quickAdd(title: title, tab: tab, date: selectedDate, projectId: selectedProjectId)
                    quickAddPresented = false
                },
                onMore: { title in
                    editorTask = QinghuiTask(
                        title: title,
                        dueDate: tab == .today ? TaskListModel.dateString(selectedDate) : "",
                        projectId: tab == .lists && selectedProjectId != "全部" ? selectedProjectId : "inbox"
                    )
                    quickAddPresented = false
                    editorPresented = true
                }
            )
#if os(iOS)
            .presentationDetents([.height(260)])
            .presentationDragIndicator(.visible)
#endif
        }
        .sheet(isPresented: $editorPresented, onDismiss: { editorTask = nil }) {
            if let editorTask {
                TaskEditorView(
                    task: editorTask,
                    isExisting: model.tasks.contains(where: { $0.id == editorTask.id }),
                    categories: model.categories,
                    projects: model.projects.filter { !$0.archived },
                    onSave: { model.save($0); editorPresented = false },
                    onDelete: { model.delete($0); editorPresented = false }
                )
            }
        }
        .sheet(isPresented: $settingsPresented) {
            SettingsView(model: model)
#if os(iOS)
                .presentationDetents([.large])
#endif
        }
        .sheet(isPresented: $newProjectPresented) {
            NewProjectSheet(folders: model.folders) { name, folderId in
                let project = TaskProject(
                    id: "project_mobile_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(8).lowercased())",
                    name: name,
                    sort: (model.projects.filter { $0.id != "inbox" }.map(\.sort).max() ?? 0) + 10,
                    folderId: folderId,
                    modifiedAt: Int64(Date().timeIntervalSince1970 * 1000)
                )
                model.saveProject(project)
                selectedProjectId = project.id
            }
        }
        .sheet(isPresented: $newCategoryPresented) {
            NewCategorySheet { name, color in
                let category = TaskCategory(
                    id: "category_mobile_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(8).lowercased())",
                    name: name,
                    color: color,
                    updatedAt: Int64(Date().timeIntervalSince1970 * 1000)
                )
                model.saveCategory(category)
                selectedCategoryId = category.id
            }
        }
    }

    private var quickAddDestination: String {
        let project = tab == .lists && selectedProjectId != "全部"
            ? model.projects.first(where: { $0.id == selectedProjectId })?.name ?? "当前清单"
            : "收件箱"
        if tab == .today {
            return "\(project) · \(TaskListModel.dateString(selectedDate))"
        }
        return project
    }

    @ViewBuilder
    private func taskList(_ listTab: TaskTab) -> some View {
        let visible = model.visibleTasks(
            for: listTab,
            date: selectedDate,
            projectId: selectedProjectId,
            categoryId: selectedCategoryId,
            tagId: selectedTagId,
            search: searchText
        )
        NavigationStack {
            VStack(spacing: 0) {
                if listTab == .today {
                    DatePicker("日期", selection: $selectedDate, displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                }
                if listTab == .lists {
                    filterControls
                }
                List {
                    if visible.isEmpty {
                        ContentUnavailableView(emptyTitle(listTab), systemImage: listTab.systemImage, description: Text(searchText.isEmpty ? "点右上角的 + 快速记下一件事" : "换个关键词试试"))
                    } else {
                        let active = visible.filter { !$0.completed }
                        let completed = visible.filter(\.completed)
                        if !active.isEmpty {
                            Section("待完成 · \(active.count)") {
                                ForEach(active) { task in taskRow(task) }
                            }
                        }
                        if !completed.isEmpty {
                            Section("已完成 · \(completed.count)") {
                                ForEach(completed) { task in taskRow(task) }
                            }
                        }
                    }
                }
            }
            .navigationTitle(title(for: listTab))
            .searchable(text: $searchText, prompt: "搜索任务")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button { settingsPresented = true } label: { Image(systemName: "gearshape") }
                }
                ToolbarItem(placement: .automatic) {
                    Button { quickAddPresented = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                        .accessibilityLabel("快速添加任务")
                }
            }
        }
    }

    private var filterControls: some View {
        VStack(spacing: 8) {
            HStack {
                Picker("清单", selection: $selectedProjectId) {
                    Text("全部清单").tag("全部")
                    ForEach(model.projects.filter { !$0.archived }) { project in
                        Text(project.name).tag(project.id)
                    }
                }
                .pickerStyle(.menu)
                Button { newProjectPresented = true } label: { Image(systemName: "plus.circle.fill") }
                    .accessibilityLabel("新建清单")
            }
            HStack {
                Picker("分类", selection: $selectedCategoryId) {
                    Text("全部分类").tag("全部")
                    ForEach(model.categories) { category in Text(category.name).tag(category.id) }
                }
                .pickerStyle(.menu)
                Button { newCategoryPresented = true } label: { Image(systemName: "plus.circle.fill") }
                    .accessibilityLabel("新建分类")
            }
            Picker("标签", selection: $selectedTagId) {
                Text("全部标签").tag("全部")
                ForEach(model.projects.flatMap(\.tags).uniqued(by: \.id)) { tag in Text("#\(tag.name)").tag(tag.id) }
            }
            .pickerStyle(.menu)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func taskRow(_ task: QinghuiTask) -> some View {
        HStack(spacing: 12) {
            Button { model.toggle(task) } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.completed ? .green : .secondary)
            }
            .buttonStyle(.plain)
            Button { editorTask = task; editorPresented = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .strikethrough(task.completed)
                        .foregroundStyle(task.completed ? .secondary : .primary)
                    if !task.note.isEmpty { Text(task.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    let items = task.checklistItems
                    if !items.isEmpty { Text("☑ \(items.filter(\.completed).count)/\(items.count)").font(.caption2).foregroundStyle(.secondary) }
                    let tags = model.projects.first(where: { $0.id == task.projectId })?.tags.filter { task.tagIds.contains($0.id) }.map(\.name) ?? []
                    if !tags.isEmpty { Text(tags.map { "#\($0)" }.joined(separator: "  ")).font(.caption2).foregroundStyle(.blue) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if task.priority != "none" { Image(systemName: "flag.fill").foregroundStyle(priorityColor(task.priority)) }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { model.delete(task) } label: { Label("删除", systemImage: "trash") }
        }
    }

    private func title(for tab: TaskTab) -> String {
        if tab == .lists, selectedProjectId != "全部" { return model.projects.first(where: { $0.id == selectedProjectId })?.name ?? "清单" }
        return tab.rawValue
    }

    private func emptyTitle(_ tab: TaskTab) -> String {
        switch tab {
        case .inbox: "收件箱空空的"
        case .today: "今天还没有安排"
        case .upcoming: "未来没有待办"
        case .lists: "这份清单还没有任务"
        }
    }

    private func priorityColor(_ value: String) -> Color {
        switch value {
        case "high": .red
        case "medium": .orange
        case "low": .blue
        default: .secondary
        }
    }
}

private extension Array {
    func uniqued<ID: Hashable>(by keyPath: KeyPath<Element, ID>) -> [Element] {
        var seen = Set<ID>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}
