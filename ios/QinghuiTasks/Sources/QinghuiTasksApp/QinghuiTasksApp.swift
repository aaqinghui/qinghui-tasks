import SwiftUI

@main
struct QinghuiTasksApp: App {
    @State private var model = TaskListModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
        }
    }
}
