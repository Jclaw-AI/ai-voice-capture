import SwiftUI

@MainActor
final class TasksVM: ObservableObject {
    @Published var todos: [APIClient.TodoItem] = []
    @Published var loading = false

    func load() async {
        loading = true
        todos = (try? await APIClient.shared.insightsTodos()) ?? []
        loading = false
    }

    func setDone(_ item: APIClient.TodoItem, _ done: Bool) async {
        guard let idx = todos.firstIndex(where: { $0.key == item.key }) else { return }
        guard todos[idx].done != done else { return }
        todos[idx].done = done
        await APIClient.shared.toggleTodo(key: item.key, done: done)
    }

    func completeAllPending() async {
        for t in todos where !t.done {
            await setDone(t, true)
        }
    }
}

/// To-dos grouped by source recording
private struct TodoGroup: Identifiable {
    let id: String
    let title: String
    let time: Date?
    let scene: String?
    let items: [APIClient.TodoItem]
}

struct TasksView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var vm = TasksVM()

    private var pendingGroups: [TodoGroup] {
        let pend = vm.todos.filter { !$0.done }
        let grouped = Dictionary(grouping: pend, by: { $0.recordingId ?? "—" })
        return grouped.map { rid, items in
            let f = items.first
            return TodoGroup(id: rid, title: f?.recordingTitle ?? L("tasks.unknownSource"),
                             time: f?.recordingTime, scene: f?.scene, items: items)
        }.sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }
    private var doneItems: [APIClient.TodoItem] { vm.todos.filter { $0.done } }
    private var pendingCount: Int { vm.todos.filter { !$0.done }.count }

    var body: some View {
        NavigationStack {
            Group {
                if appState.serviceMode == .local {
                    note(L("insights.localNote.title"), L("insights.localNote.body"))
                } else if vm.loading && vm.todos.isEmpty {
                    ProgressView(L("common.loading")).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.todos.isEmpty {
                    note(L("tasks.empty"), L("tasks.empty.sub"))
                } else {
                    List {
                        ForEach(pendingGroups) { g in
                            Section {
                                ForEach(g.items) { todo in row(todo) }
                            } header: {
                                groupHeader(g)
                            }
                        }
                        if !doneItems.isEmpty {
                            Section(header: Text(L("tasks.completed") + " (\(doneItems.count))")) {
                                ForEach(doneItems) { todo in row(todo) }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle(L("tab.tasks"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if pendingCount > 0 {
                        Button { Task { await vm.completeAllPending() } } label: {
                            Label(L("tasks.completeAll"), systemImage: "checkmark.circle")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await vm.load() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .task { if appState.serviceMode == .cloud { await vm.load() } }
            .refreshable { if appState.serviceMode == .cloud { await vm.load() } }
        }
    }

    private func groupHeader(_ g: TodoGroup) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform").font(.caption2)
            Text(g.title).lineLimit(1)
            if let t = g.time { Text("· \(localizedDateTime(t))") }
            if let s = g.scene, s != "general" { Text("· \(sceneLabel(s))") }
        }
        .font(.caption).textCase(nil)
    }

    private func sceneLabel(_ s: String) -> String {
        switch s {
        case "sales": return L("scene.sales")
        case "meeting": return L("scene.meeting")
        case "schedule": return L("scene.schedule")
        default: return L("scene.general")
        }
    }

    private func row(_ todo: APIClient.TodoItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { Task { await vm.setDone(todo, !todo.done) } } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(todo.done ? Brand.green : Theme.primary)
            }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(todo.content)
                    .font(.subheadline)
                    .strikethrough(todo.done)
                    .foregroundStyle(todo.done ? .secondary : .primary)
                HStack(spacing: 8) {
                    if let a = todo.assignee, !a.isEmpty { Text(a) }
                    if let d = todo.deadline, !d.isEmpty { Text("· \(d)") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !todo.done {
                // Add to iOS Reminders; on success mark as done and collapse into "Done"
                ReminderButton(todo: todo, onReminded: { Task { await vm.setDone(todo, true) } })
            }
        }
        .padding(.vertical, 2)
    }

    private func note(_ title: String, _ sub: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checklist").font(.system(size: 52)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(sub).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
