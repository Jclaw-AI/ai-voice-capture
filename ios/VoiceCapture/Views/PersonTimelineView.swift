import SwiftUI

struct PersonTimelineView: View {
    @EnvironmentObject var appState: AppState
    let name: String
    @State private var items: [APIClient.PersonItem] = []
    @State private var loading = true
    @State private var openRow: RecordingRow?

    var body: some View {
        List {
            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if items.isEmpty {
                Text(L("person.empty")).foregroundStyle(.secondary)
            } else {
                ForEach(items) { it in
                    Button { Task { await open(it.recordingId) } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "waveform").font(.caption).foregroundStyle(Theme.primary)
                                Text(it.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                Spacer()
                                if let t = it.time, let d = ISO8601DateFormatter().date(from: t) {
                                    Text(localizedDateTime(d)).font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            if let s = it.summary, !s.isEmpty {
                                Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $openRow) { row in
            NavigationStack { RecordingDetailView(row: row).environmentObject(appState) }
        }
    }

    private func load() async {
        loading = true
        items = (try? await APIClient.shared.personTimeline(name: name).items) ?? []
        loading = false
    }
    private func open(_ id: String) async {
        guard let rec = try? await APIClient.shared.getRecording(id: id) else { return }
        openRow = RecordingRow(id: rec.id, title: rec.fileName, createdAt: rec.createdAt,
                               duration: rec.duration, status: rec.status, isLocal: false,
                               source: rec.syncSource, remote: rec, local: nil)
    }
}

struct GlossaryView: View {
    @EnvironmentObject var loc: Localizer
    @State private var items: [APIClient.GlossaryItem] = []
    @State private var wrong = ""
    @State private var right = ""

    var body: some View {
        List {
            Section { Text(L("glossary.hint")).font(.caption).foregroundStyle(.secondary) }
            Section(L("glossary.add")) {
                TextField(L("glossary.wrong"), text: $wrong)
                TextField(L("glossary.right"), text: $right)
                Button(L("glossary.addBtn")) { Task { await add() } }
                    .disabled(wrong.trimmingCharacters(in: .whitespaces).isEmpty || right.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !items.isEmpty {
                Section(L("glossary.list")) {
                    ForEach(items) { it in
                        HStack { Text(it.wrong).foregroundStyle(.secondary); Image(systemName: "arrow.right").font(.caption2); Text(it.right) }
                    }.onDelete { idx in Task { await del(idx) } }
                }
            }
        }
        .navigationTitle(L("glossary.title"))
        .task { await load() }
    }
    private func load() async { items = (try? await APIClient.shared.glossaryList()) ?? [] }
    private func add() async {
        try? await APIClient.shared.glossaryAdd(wrong: wrong.trimmingCharacters(in: .whitespaces), right: right.trimmingCharacters(in: .whitespaces))
        wrong = ""; right = ""; await load()
    }
    private func del(_ idx: IndexSet) async {
        for i in idx { try? await APIClient.shared.glossaryDelete(id: items[i].id) }
        await load()
    }
}
