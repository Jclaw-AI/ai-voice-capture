import SwiftUI

@MainActor
final class InsightsVM: ObservableObject {
    @Published var portrait: String?
    @Published var topTags: [String] = []
    @Published var people: [APIClient.Person] = []
    @Published var todos: [APIClient.TodoItem] = []
    @Published var loading = false
    @Published var basedOn = 0
    @Published var digest: APIClient.Digest?
    @Published var portraitLoading = false

    func load() async {
        loading = true
        // Load the fast data first (DB queries) and render immediately
        async let pe = try? APIClient.shared.insightsPeople()
        async let td = try? APIClient.shared.insightsTodos()
        async let dg = try? APIClient.shared.digest()
        let (peopleR, todosR, digestR) = await (pe, td, dg)
        people = peopleR ?? []
        todos = todosR ?? []
        digest = digestR
        loading = false
        // The portrait needs an LLM call and is slow; load it separately in the background
        portraitLoading = true
        Task { @MainActor in
            if let p = try? await APIClient.shared.insightsPortrait() {
                portrait = p.portrait; topTags = p.topTags ?? []; basedOn = p.basedOn
            }
            portraitLoading = false
        }
    }

    func toggle(_ item: APIClient.TodoItem) async {
        guard let idx = todos.firstIndex(where: { $0.key == item.key }) else { return }
        todos[idx].done.toggle()
        await APIClient.shared.toggleTodo(key: item.key, done: todos[idx].done)
    }
}

struct ReminderButton: View {
    let todo: APIClient.TodoItem
    var onReminded: (() -> Void)? = nil   // Called after adding to iOS Reminders succeeds (marks done)
    @State private var state = 0  // 0 idle, 1 working, 3 fail
    var body: some View {
        Button {
            state = 1
            Task {
                let notes = [todo.assignee, todo.deadline].compactMap { $0 }.joined(separator: " · ")
                let ok = await CalendarManager.addReminder(title: todo.content, notes: notes.isEmpty ? nil : notes, dueISO: todo.dueISO)
                if ok { state = 0; onReminded?() } else { state = 3 }
            }
        } label: {
            switch state {
            case 1: ProgressView().scaleEffect(0.7)
            case 3: Image(systemName: "exclamationmark.circle").foregroundStyle(Brand.red)
            default: Image(systemName: "bell.badge.fill").foregroundStyle(Theme.primary)
            }
        }
        .buttonStyle(.plain)
        .disabled(state == 1)
    }
}

private struct PersonChip: View {
    let person: APIClient.Person
    let maxCount: Int
    var body: some View {
        let scale = Double(person.count) / Double(maxCount)
        Text("\(person.name) · \(person.count)")
            .font(.system(size: 13.0 + scale * 11.0, weight: scale > 0.6 ? .bold : .medium))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.primary.opacity(0.12 + scale * 0.25))
            .foregroundStyle(Theme.primary)
            .clipShape(Capsule())
    }
}

struct AIInsightsView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var vm = InsightsVM()
    @State private var showAsk = false

    var body: some View {
        NavigationStack {
            Group {
                if appState.serviceMode == .local {
                    localNote
                } else if vm.loading && vm.people.isEmpty && vm.todos.isEmpty {
                    ProgressView(L("common.loading")).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    content
                }
            }
            .navigationTitle(L("insights.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await vm.load() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .task { if appState.serviceMode == .cloud { await vm.load() } }
            .refreshable { if appState.serviceMode == .cloud { await vm.load() } }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                askEntry
                if let d = vm.digest, (d.narrative != nil || d.recordingCount > 0) { digestCard(d) }
                portraitCard
                if !vm.people.isEmpty { peopleCard }
            }
            .padding()
        }
    }

    // "Ask my recordings" entry
    private var askEntry: some View {
        Button { showAsk = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(.white)
                Text(L("ask.entry")).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Spacer()
                Image(systemName: "arrow.right.circle.fill").foregroundStyle(.white.opacity(0.9))
            }
            .padding(14)
            .background(Theme.gradient)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showAsk) { AskView().environmentObject(appState) }
    }

    // Recent briefing
    private func digestCard(_ d: APIClient.Digest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("insights.digest"), systemImage: "newspaper.fill").font(.headline)
            if let n = d.narrative, !n.isEmpty {
                Text(n).font(.subheadline)
            }
            HStack(spacing: 14) {
                stat("\(d.recordingCount)", L("insights.digest.recs"))
                stat("\(d.pendingTodos)", L("insights.digest.pending"))
                if !d.topPeople.isEmpty { stat("\(d.topPeople.count)", L("insights.digest.people")) }
            }
            .padding(.top, 4)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
    private func stat(_ v: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(v).font(.title3.bold()).foregroundStyle(Theme.primary)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    // User portrait
    private var portraitCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ZStack {
                    Circle().fill(Theme.gradient).frame(width: 40, height: 40)
                    Image(systemName: "sparkles").foregroundStyle(.white)
                }
                Text(L("insights.portrait")).font(.headline)
                Spacer()
                if vm.basedOn > 0 { Text(String(format: L("insights.basedOn"), vm.basedOn)).font(.caption).foregroundStyle(.secondary) }
            }
            if let p = vm.portrait, !p.isEmpty {
                Text(p).font(.subheadline).foregroundStyle(.primary)
            } else if vm.portraitLoading {
                HStack(spacing: 6) { ProgressView().scaleEffect(0.8); Text(L("insights.portraitLoading")).font(.subheadline).foregroundStyle(.secondary) }
            } else {
                Text(L("insights.noPortrait"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if !vm.topTags.isEmpty { FlowTags(tags: vm.topTags) }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // People map: more mentions, larger bubble
    private var peopleCard: some View {
        let maxCount = max(vm.people.map { $0.count }.max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Label(L("insights.people"), systemImage: "person.2.fill").font(.headline)
            FlexibleView(data: vm.people, spacing: 10, lineSpacing: 10) { person in
                NavigationLink { PersonTimelineView(name: person.name).environmentObject(appState) } label: {
                    PersonChip(person: person, maxCount: maxCount)
                }.buttonStyle(.plain)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // To-dos: check to clear
    private var todosCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("insights.todos"), systemImage: "checklist").font(.headline)
            if vm.todos.isEmpty {
                Text(L("insights.noTodos"))
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(vm.todos) { todo in
                    Button { Task { await vm.toggle(todo) } } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(todo.done ? Brand.green : Theme.primary)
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
                            ReminderButton(todo: todo)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var localNote: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.gradient).frame(width: 64, height: 64)
                Image(systemName: "sparkles").font(.title).foregroundStyle(.white)
            }
            Text(L("insights.localNote.title")).font(.headline)
            Text(L("insights.localNote.body"))
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
