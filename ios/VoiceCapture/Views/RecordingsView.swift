import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

/// Unified list row (cloud / local)
struct RecordingRow: Identifiable {
    let id: String
    let title: String
    let createdAt: Date
    let duration: Double
    let status: String
    let isLocal: Bool
    var source: String = "app"   // app / import / device
    var remote: Recording?
    var local: LocalRecording?
}

/// Normalizes the source (legacy values are mapped too)
func normalizedSource(_ s: String) -> String {
    switch s {
    case "device", "card", "ble":  return "device"
    case "import":       return "import"
    default:             return "app"
    }
}

/// Source -> icon + label (accepts legacy values)
@MainActor
func sourceMeta(_ s: String) -> (icon: String, label: String) {
    switch normalizedSource(s) {
    case "device":  return ("recordingtape", L("source.device"))
    case "import":  return ("square.and.arrow.down", L("source.import"))
    default:        return ("mic.fill", L("source.app"))
    }
}

@MainActor
final class RecordingsViewModel: ObservableObject {
    @Published var rows: [RecordingRow] = []        // Filtered and sorted rows shown in the list
    @Published var loading = false
    @Published var errorMsg: String?

    private var allRows: [RecordingRow] = []        // All rows
    var hasAnyData: Bool { !allRows.isEmpty }

    // Filter / sort
    @Published var sortNewestFirst = true { didSet { apply() } }
    @Published var sourceFilter: String? = nil      { didSet { apply() } }  // nil = all, app/import/device
    @Published var monthFilter: String? = nil       { didSet { apply() } }  // nil = all, otherwise "yyyy-MM"

    /// Months present in the data (newest first)
    var availableMonths: [(key: String, label: String)] {
        var seen = [String: Date]()
        for r in allRows { seen[monthKey(r.createdAt)] = r.createdAt }
        return seen.keys.sorted(by: >).map { ($0, localizedMonthLabel(seen[$0]!)) }
    }

    private func apply() {
        var list = allRows
        if let s = sourceFilter {
            list = list.filter { normalizedSource($0.source) == s }
        }
        if let m = monthFilter {
            list = list.filter { monthKey($0.createdAt) == m }
        }
        list.sort { sortNewestFirst ? $0.createdAt > $1.createdAt : $0.createdAt < $1.createdAt }
        rows = list
    }

    func refresh(mode: ServiceMode) async {
        errorMsg = nil
        switch mode {
        case .cloud:
            loading = true
            do {
                let recs = try await APIClient.shared.listRecordings()
                allRows = recs.map { rec in
                    RecordingRow(id: rec.id, title: rec.fileName, createdAt: rec.createdAt,
                                 duration: rec.duration, status: rec.status, isLocal: false,
                                 source: rec.syncSource, remote: rec, local: nil)
                }
            } catch {
                errorMsg = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
            loading = false
        case .local:
            let items = LocalStore.shared.load()
            allRows = items.map { item in
                RecordingRow(id: item.id, title: item.fileName, createdAt: item.createdAt,
                             duration: item.duration, status: "local", isLocal: true,
                             source: item.source, remote: nil, local: item)
            }
        }
        // Reset the month filter if it no longer exists in the new data
        if let m = monthFilter, !availableMonths.contains(where: { $0.key == m }) { monthFilter = nil }
        apply()
    }

    func delete(_ row: RecordingRow, mode: ServiceMode) async {
        switch mode {
        case .cloud:
            guard let rec = row.remote else { return }
            try? await APIClient.shared.deleteRecording(id: rec.id)
        case .local:
            if let item = row.local { LocalStore.shared.delete(item) }
        }
        await refresh(mode: mode)
    }
}

struct RecordingsView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var vm = RecordingsViewModel()
    @State private var showRecorder = false
    @State private var showImporter = false
    @State private var importing = false
    @State private var importMsg: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar   // Always shown so it does not disappear
                Group {
                    if vm.loading && vm.rows.isEmpty {
                        ProgressView(L("common.loading")).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if vm.rows.isEmpty {
                        emptyState
                    } else {
                        list
                    }
                }
            }
            .navigationTitle(L("rec.title"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 5) {
                        Image(systemName: appState.serviceMode.icon)
                            .font(.system(size: 11, weight: .semibold))
                        Text(appState.serviceMode.title)
                            .font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.primary.opacity(0.12))
                    .foregroundStyle(Theme.primary)
                    .clipShape(Capsule())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showImporter = true } label: {
                        Label(L("rec.import"), systemImage: "arrow.down.doc")
                    }
                    .disabled(importing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await vm.refresh(mode: appState.serviceMode) } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.audio, .mpeg4Audio, .mp3, .wav],
                          allowsMultipleSelection: false) { result in
                Task { await importAudio(result) }
            }
            .overlay(alignment: .top) {
                if importing {
                    HStack(spacing: 8) { ProgressView(); Text(L("import.processing")) }
                        .font(.caption).padding(10).background(.ultraThinMaterial)
                        .clipShape(Capsule()).padding(.top, 6)
                } else if let m = importMsg {
                    Text(m).font(.caption).padding(10).background(.ultraThinMaterial)
                        .clipShape(Capsule()).padding(.top, 6)
                        .onAppear { Task { try? await Task.sleep(nanoseconds: 2_500_000_000); importMsg = nil } }
                }
            }
            .safeAreaInset(edge: .bottom) {
                recordButton
            }
            .task { await vm.refresh(mode: appState.serviceMode) }
            .refreshable { await vm.refresh(mode: appState.serviceMode) }
            .sheet(isPresented: $showRecorder) {
                RecorderSheet {
                    Task { await vm.refresh(mode: appState.serviceMode) }
                }
                .environmentObject(appState)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                // Sort
                Menu {
                    Button { vm.sortNewestFirst = true } label: {
                        Label(L("rec.sort.newest"), systemImage: vm.sortNewestFirst ? "checkmark" : "")
                    }
                    Button { vm.sortNewestFirst = false } label: {
                        Label(L("rec.sort.oldest"), systemImage: vm.sortNewestFirst ? "" : "checkmark")
                    }
                } label: {
                    chip(icon: "arrow.up.arrow.down",
                         text: vm.sortNewestFirst ? L("rec.sort.newest") : L("rec.sort.oldest"),
                         active: false)
                }
                // Source filter
                Menu {
                    Button { vm.sourceFilter = nil } label: { filterItem(L("common.all"), vm.sourceFilter == nil) }
                    Button { vm.sourceFilter = "device" } label: { filterItem(L("source.device"), vm.sourceFilter == "device") }
                    Button { vm.sourceFilter = "app" } label: { filterItem(L("source.app"), vm.sourceFilter == "app") }
                    Button { vm.sourceFilter = "import" } label: { filterItem(L("source.import"), vm.sourceFilter == "import") }
                } label: {
                    chip(icon: "line.3.horizontal.decrease.circle",
                         text: vm.sourceFilter == nil ? L("rec.filter.source") : sourceMeta(vm.sourceFilter!).label,
                         active: vm.sourceFilter != nil)
                }
                // Month filter
                Menu {
                    Button { vm.monthFilter = nil } label: { filterItem(L("common.all"), vm.monthFilter == nil) }
                    ForEach(vm.availableMonths, id: \.key) { m in
                        Button { vm.monthFilter = m.key } label: { filterItem(m.label, vm.monthFilter == m.key) }
                    }
                } label: {
                    chip(icon: "calendar",
                         text: vm.monthFilter == nil ? L("rec.filter.month")
                             : (vm.availableMonths.first { $0.key == vm.monthFilter }?.label ?? L("rec.filter.month")),
                         active: vm.monthFilter != nil)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .frame(height: 50)                 // Fixed height so the List below cannot collapse it to zero
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.cardBg.opacity(0.4))
    }

    private func chip(icon: String, text: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2)
            Text(text).font(.caption.weight(.medium))
            Image(systemName: "chevron.down").font(.system(size: 8))
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(active ? Theme.primary.opacity(0.18) : Theme.primary.opacity(0.07))
        .overlay(Capsule().strokeBorder(Theme.primary.opacity(active ? 0.5 : 0.2), lineWidth: 1))
        .foregroundStyle(active ? Theme.primary : Color.primary)
        .clipShape(Capsule())
    }

    @ViewBuilder
    private func filterItem(_ text: String, _ selected: Bool) -> some View {
        if selected { Label(text, systemImage: "checkmark") } else { Text(text) }
    }

    private var list: some View {
        List {
            if let errorMsg = vm.errorMsg {
                Text(errorMsg).foregroundStyle(.red).font(.footnote)
            }
            ForEach(vm.rows) { row in
                NavigationLink {
                    RecordingDetailView(row: row)
                        .environmentObject(appState)
                } label: {
                    RecordingRowView(row: row)
                }
            }
            .onDelete { idx in
                Task {
                    for i in idx { await vm.delete(vm.rows[i], mode: appState.serviceMode) }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text(L("rec.empty.title"))
                .font(.headline)
            Text(appState.serviceMode == .cloud
                 ? L("rec.empty.cloud")
                 : L("rec.empty.local"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func importAudio(_ result: Result<[URL], Error>) async {
        guard case .success(let urls) = result, let src = urls.first else { return }
        importing = true
        defer { importing = false }
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }

        // Copy to a temp directory (keep the extension)
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "_" + src.lastPathComponent)
        do {
            try? FileManager.default.removeItem(at: tmp)
            try FileManager.default.copyItem(at: src, to: tmp)
        } catch {
            importMsg = L("import.failed"); return
        }
        // Duration
        let dur = (try? await AVURLAsset(url: tmp).load(.duration).seconds) ?? 0

        switch appState.serviceMode {
        case .cloud:
            do {
                _ = try await APIClient.shared.uploadRecording(
                    fileURL: tmp, recordedAt: Date(), scene: appState.analysisScene, source: "import")
                try? FileManager.default.removeItem(at: tmp)
                importMsg = L("import.ok")
            } catch {
                importMsg = (error as? APIError)?.errorDescription ?? L("import.failed")
            }
        case .local:
            if LocalStore.shared.importFile(from: tmp, duration: dur) != nil {
                importMsg = L("import.ok")
            } else {
                importMsg = L("import.failed")
            }
            try? FileManager.default.removeItem(at: tmp)
        }
        await vm.refresh(mode: appState.serviceMode)
    }

    private var recordButton: some View {
        Button {
            showRecorder = true
        } label: {
            HStack {
                Image(systemName: "mic.fill")
                Text(L("rec.manual")).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.gradient)
            .foregroundStyle(.white)
            .clipShape(Capsule())
            .shadow(color: Theme.primary.opacity(0.4), radius: 10, y: 4)
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 8)
    }
}

struct RecordingRowView: View {
    let row: RecordingRow

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.statusColor(row.status).opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "waveform")
                    .foregroundStyle(Color.statusColor(row.status))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(row.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(localizedDateTime(row.createdAt))
                    Text("·")
                    Text(formatDuration(row.duration))
                    let m = sourceMeta(row.source)
                    Label(m.label, systemImage: m.icon)
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.primary.opacity(0.10))
                        .clipShape(Capsule())
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer()
            Text(statusLabel(row.status))
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.statusColor(row.status).opacity(0.15))
                .foregroundStyle(Color.statusColor(row.status))
                .clipShape(Capsule())
        }
        .padding(.vertical, 4)
    }
}

func formatDuration(_ seconds: Double) -> String {
    let total = Int(seconds)
    let m = total / 60
    let s = total % 60
    return String(format: "%d:%02d", m, s)
}
