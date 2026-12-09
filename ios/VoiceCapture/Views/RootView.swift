import SwiftUI

struct RootView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        if appState.isLoggedIn {
            MainTabView()
        } else {
            LoginView()
        }
    }
}

enum AppTab: Int { case recordings, devices, ai, tasks, me }

struct MainTabView: View {
    @EnvironmentObject var appState: AppState
    @State private var tab: AppTab = .recordings

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .recordings: RecordingsView()
                case .devices: SourcesView()
                case .ai: AIInsightsView()
                case .tasks: TasksView()
                case .me: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            CustomTabBar(tab: $tab)   // Below the content so it is never covered
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

/// Custom tab bar: 5 items, with a raised round "AI" button in the middle
private struct CustomTabBar: View {
    @Binding var tab: AppTab

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            item(.recordings, "waveform", L("tab.recordings"))
            item(.devices, "tray.and.arrow.down", L("tab.devices"))
            centerAI
            item(.tasks, "checklist", L("tab.tasks"))
            item(.me, "person.crop.circle", L("tab.me"))
        }
        .padding(.horizontal, 6)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background(.bar, ignoresSafeAreaEdges: .bottom)   // Background extends to the bottom edge (including the home indicator area)
        .overlay(Divider(), alignment: .top)
    }

    private func item(_ t: AppTab, _ icon: String, _ title: String) -> some View {
        let active = tab == t
        return Button {
            tab = t
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 20))
                Text(title).font(.system(size: 10))
            }
            .foregroundStyle(active ? Theme.primary : Color.secondary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // Waveform bar heights (match the brand logo)
    private let waveHeights: [CGFloat] = [0.35, 0.6, 0.9, 0.6, 0.35]

    private var centerAI: some View {
        let active = tab == .ai
        let d: CGFloat = 46
        return Button {
            tab = .ai
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .fill(Theme.gradient)
                        .frame(width: d, height: d)
                        .shadow(color: Theme.primary.opacity(active ? 0.45 : 0.3), radius: 6, y: 2)
                    // Brand waveform
                    HStack(spacing: d * 0.06) {
                        ForEach(waveHeights.indices, id: \.self) { i in
                            Capsule().fill(.white)
                                .frame(width: d * 0.075, height: d * 0.5 * waveHeights[i])
                        }
                    }
                    // AI sparkle
                    Image(systemName: "sparkle")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: d * 0.30, y: -d * 0.30)
                }
                Text(L("tab.ai")).font(.system(size: 10))
                    .foregroundStyle(active ? Theme.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
