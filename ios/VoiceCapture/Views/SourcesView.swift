import SwiftUI
import UIKit

/// Recording sources: phone microphone, audio file import, and external devices.
///
/// No vendor drivers are included. An external recorder connects through a small adapter
/// that uploads standard audio files to the server's POST /api/v1/ingest
/// (see adapters/ in the repository).
struct SourcesView: View {
    @EnvironmentObject var appState: AppState
    @State private var devices: [APIClient.DeviceInfo] = []
    @State private var ingestURL = ""
    @State private var message: String?
    @State private var working = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    sourceRow("mic.fill", L("sources.mic"), L("sources.mic.sub"))
                    sourceRow("arrow.down.doc", L("sources.file"), L("sources.file.sub"))
                }

                Section {
                    sourceRow("recordingtape", L("sources.device"), L("sources.device.sub"))
                    if appState.serviceMode == .cloud {
                        LabeledContent(L("sources.endpoint")) {
                            Text(ingestURL).font(.caption.monospaced()).textSelection(.enabled)
                        }
                        Button {
                            Task { await createToken() }
                        } label: {
                            Label(L("sources.token"), systemImage: "key")
                        }
                        .disabled(working)
                        if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                    } else {
                        Text(L("sources.token.cloudOnly")).font(.caption).foregroundStyle(.secondary)
                    }
                } footer: {
                    if appState.serviceMode == .cloud {
                        Text("\(L("sources.example")):\ncurl -H \"Authorization: Bearer $TOKEN\" -F file=@memo.wav -F device_id=my-recorder \(ingestURL)")
                            .font(.caption2.monospaced())
                    }
                }

                if appState.serviceMode == .cloud {
                    Section(L("sources.devices")) {
                        if devices.isEmpty {
                            Text(L("sources.devices.empty")).foregroundStyle(.secondary)
                        }
                        ForEach(devices) { d in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.deviceName)
                                Text(d.deviceUuid).font(.caption.monospaced()).foregroundStyle(.secondary)
                                if let t = d.lastSyncAt {
                                    Text("\(L("sources.lastSync")): \(t.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(L("sources.title"))
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func sourceRow(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.primary).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.semibold))
                Text(sub).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        ingestURL = await APIClient.shared.ingestURL
        guard appState.serviceMode == .cloud else { return }
        devices = (try? await APIClient.shared.listDevices()) ?? []
    }

    private func createToken() async {
        working = true
        defer { working = false }
        do {
            let r = try await APIClient.shared.createDeviceToken(name: UIDevice.current.name)
            UIPasteboard.general.string = r.accessToken
            message = L("sources.token.copied")
        } catch {
            message = error.localizedDescription
        }
    }
}
