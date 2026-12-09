import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var loc: Localizer
    @State private var showLogoutConfirm = false
    @State private var showServerConfig = false
    @State private var serverURL = ""

    var body: some View {
        NavigationStack {
            List {
                // Account card
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(Theme.gradient).frame(width: 56, height: 56)
                            Image(systemName: appState.serviceMode == .cloud ? "person.fill" : "iphone")
                                .font(.title2).foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(displayName).font(.headline)
                            Text(displaySub).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                // Service mode
                Section(L("settings.serviceMode")) {
                    HStack {
                        Label(appState.serviceMode.title, systemImage: appState.serviceMode.icon)
                        Spacer()
                        Text(appState.serviceMode == .cloud ? L("settings.cloudAnalysis") : L("settings.localOnly"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text(appState.serviceMode.subtitle)
                        .font(.caption).foregroundStyle(.secondary)
                }

                // Language
                Section(L("settings.language")) {
                    Picker(L("settings.language"), selection: Binding(
                        get: { loc.lang },
                        set: { loc.setLang($0) }
                    )) {
                        ForEach(AppLanguage.allCases, id: \.self) { l in
                            Text(l.displayName).tag(l)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // Analysis scene (cloud mode)
                if appState.serviceMode == .cloud {
                    Section {
                        Picker(L("settings.scene"), selection: $appState.analysisScene) {
                            Text(L("scene.auto")).tag("auto")
                            Text(L("scene.general")).tag("general")
                            Text(L("scene.sales")).tag("sales")
                            Text(L("scene.meeting")).tag("meeting")
                            Text(L("scene.schedule")).tag("schedule")
                        }
                        NavigationLink {
                            GlossaryView()
                        } label: {
                            Label(L("glossary.title"), systemImage: "character.book.closed")
                        }
                    } header: { Text(L("settings.scene")) } footer: {
                        Text(L("settings.sceneHint"))
                    }
                }

                // Cloud settings
                if appState.serviceMode == .cloud {
                    Section(L("settings.cloudService")) {
                        if let user = appState.currentUser {
                            row(L("settings.plan"), value: planLabel(user.plan))
                            row(L("settings.aiUsage"), value: "\(user.aiQuotaUsed)")
                        }
                        Button {
                            serverURL = appState.serverURL
                            showServerConfig = true
                        } label: {
                            HStack {
                                Text(L("settings.serverAddress")).foregroundStyle(.primary)
                                Spacer()
                                Text(appState.serverURL).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }

                // Voiceprints (cloud)
                if appState.serviceMode == .cloud {
                    Section {
                        NavigationLink {
                            VoiceprintsView()
                        } label: {
                            Label(L("voiceprint.title"), systemImage: "waveform.circle.fill")
                        }
                    } footer: {
                        Text(L("voiceprint.settingsHint"))
                    }
                }

                // About
                Section(L("settings.about")) {
                    row(L("settings.version"), value: appVersion)
                    NavigationLink(L("legal.privacy")) {
                        LegalView(slug: "privacy", titleKey: "legal.privacy")
                    }
                    NavigationLink(L("legal.terms")) {
                        LegalView(slug: "terms", titleKey: "legal.terms")
                    }
                }

                // Sign out
                Section {
                    Button(role: .destructive) {
                        showLogoutConfirm = true
                    } label: {
                        Text(appState.serviceMode == .cloud ? L("settings.logout") : L("settings.exitLocal"))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(L("settings.title"))
            .confirmationDialog(L("settings.confirmExit"), isPresented: $showLogoutConfirm, titleVisibility: .visible) {
                Button(L("settings.exit"), role: .destructive) { appState.logout() }
                Button(L("common.cancel"), role: .cancel) { }
            } message: {
                Text(appState.serviceMode == .local
                     ? L("settings.exit.localMsg")
                     : L("settings.exit.cloudMsg"))
            }
            .sheet(isPresented: $showServerConfig) {
                ServerConfigSheet(serverURL: $serverURL) { url in
                    appState.updateServerURL(url)
                }
            }
        }
    }

    private var displayName: String {
        appState.serviceMode == .cloud ? (appState.currentUser?.username ?? L("settings.defaultUser")) : appState.localName
    }
    private var displaySub: String {
        appState.serviceMode == .cloud ? (appState.currentUser?.email ?? "") : L("settings.localMode")
    }

    private func row(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    // Reads the real version/build baked into the bundle at build time,
    // so it always matches what was shipped to TestFlight.
    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "—"
        let b = info?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }

    private func planLabel(_ plan: String) -> String {
        switch plan {
        case "free": return L("plan.free")
        case "pro": return L("plan.pro")
        case "enterprise": return L("plan.enterprise")
        default: return plan
        }
    }
}
