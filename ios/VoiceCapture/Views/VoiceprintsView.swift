import SwiftUI

struct VoiceprintsView: View {
    @EnvironmentObject var loc: Localizer
    @StateObject private var player = AudioPlayer()
    @State private var profiles: [APIClient.VoiceProfile] = []
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var playingId: String?
    @State private var renaming: APIClient.VoiceProfile?
    @State private var renameText = ""
    @State private var mergingFrom: APIClient.VoiceProfile?

    var body: some View {
        List {
            Section {
                Text(L("voiceprint.hint")).font(.caption).foregroundStyle(.secondary)
            }
            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if profiles.isEmpty {
                Text(L("voiceprint.empty")).foregroundStyle(.secondary)
            } else {
                ForEach(profiles) { p in
                    HStack(spacing: 12) {
                        // Preview sample
                        Button {
                            Task { await playSample(p) }
                        } label: {
                            Image(systemName: playingId == p.id ? "stop.circle.fill" : "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(p.hasSample ? Theme.primary : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .disabled(!p.hasSample)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.subheadline.weight(.medium))
                            Text(L("voiceprint.samples") + "\(p.sampleCount)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            renaming = p; renameText = p.name
                        } label: {
                            Image(systemName: "pencil").foregroundStyle(.secondary)
                        }.buttonStyle(.plain)
                    }
                    .swipeActions(edge: .leading) {
                        if profiles.count > 1 {
                            Button { mergingFrom = p } label: {
                                Label(L("voiceprint.merge"), systemImage: "arrow.triangle.merge")
                            }.tint(Theme.primary)
                        }
                    }
                }
                .onDelete(perform: delete)
            }
        }
        .navigationTitle(L("voiceprint.title"))
        .task { await load() }
        .refreshable { await load() }
        .onDisappear { player.stop() }
        .overlay(alignment: .bottom) {
            if let e = errorMsg {
                Text(e).font(.caption).padding(8).background(.ultraThinMaterial).clipShape(Capsule()).padding()
            }
        }
        .sheet(item: $renaming) { p in
            NavigationStack {
                Form {
                    Section(L("voiceprint.rename")) {
                        TextField(L("detail.speakers.namePlaceholder"), text: $renameText)
                    }
                }
                .navigationTitle(L("voiceprint.rename"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { renaming = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("common.save")) { Task { await rename(p) } }
                    }
                }
            }
            .presentationDetents([.height(180)])
        }
        .sheet(item: $mergingFrom) { from in
            NavigationStack {
                List {
                    Section {
                        Text(String(format: L("voiceprint.mergeHint"), from.name))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(profiles.filter { $0.id != from.id }) { target in
                        Button { Task { await merge(from, into: target) } } label: {
                            HStack {
                                Image(systemName: "person.crop.circle.fill").foregroundStyle(Theme.primary)
                                Text(target.name)
                                Spacer()
                                Text(L("voiceprint.mergeInto")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .navigationTitle(L("voiceprint.merge"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { mergingFrom = nil } } }
            }
        }
    }

    private func merge(_ from: APIClient.VoiceProfile, into target: APIClient.VoiceProfile) async {
        mergingFrom = nil
        try? await APIClient.shared.mergeVoiceProfile(id: from.id, into: target.id)
        await load()
    }

    private func load() async {
        loading = true; errorMsg = nil
        do { profiles = try await APIClient.shared.getVoiceProfiles() }
        catch { errorMsg = (error as? APIError)?.errorDescription ?? "\(error)" }
        loading = false
    }

    private func playSample(_ p: APIClient.VoiceProfile) async {
        if playingId == p.id { player.stop(); playingId = nil; return }
        do {
            let url = try await APIClient.shared.downloadVoiceSample(id: p.id)
            if player.load(url: url) { player.play(); playingId = p.id }
        } catch {
            errorMsg = L("voiceprint.playFailed")
        }
    }

    private func rename(_ p: APIClient.VoiceProfile) async {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = nil
        guard !name.isEmpty else { return }
        try? await APIClient.shared.renameVoiceProfile(id: p.id, name: name)
        await load()
    }

    private func delete(at offsets: IndexSet) {
        let targets = offsets.map { profiles[$0] }
        profiles.remove(atOffsets: offsets)
        Task { for t in targets { try? await APIClient.shared.deleteVoiceProfile(id: t.id) } }
    }
}
