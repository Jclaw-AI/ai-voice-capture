import Foundation
import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    @Published var isLoggedIn = false
    @Published var serviceMode: ServiceMode = .cloud
    @Published var currentUser: User?
    @Published var localName: String = L("app.localUser")
    @Published var serverURL: String = AppConfig.defaultServerURL
    /// Analysis scene: general / sales / meeting / schedule
    @Published var analysisScene: String = UserDefaults.standard.string(forKey: "analysis_scene") ?? "general" {
        didSet { UserDefaults.standard.set(analysisScene, forKey: "analysis_scene") }
    }

    private let defaults = UserDefaults.standard

    init() {
        restore()
    }

    // MARK: - Restore session

    private func restore() {
        if let modeRaw = defaults.string(forKey: "service_mode"),
           let mode = ServiceMode(rawValue: modeRaw) {
            serviceMode = mode
        }
        if let url = defaults.string(forKey: "server_url"), !url.isEmpty {
            serverURL = url
        }
        if let name = defaults.string(forKey: "local_name") {
            localName = name
        }

        switch serviceMode {
        case .cloud:
            if let token = KeychainHelper.read(key: "token"),
               let userData = defaults.data(forKey: "current_user"),
               let user = try? JSONDecoder().decode(User.self, from: userData) {
                currentUser = user
                isLoggedIn = true
                Task {
                    await APIClient.shared.setBaseURL(serverURL)
                    await APIClient.shared.setToken(token)
                }
            }
        case .local:
            if defaults.bool(forKey: "local_logged_in") {
                isLoggedIn = true
            }
            // Local mode still needs baseURL for one-shot API analysis
            Task { await APIClient.shared.setBaseURL(serverURL) }
        }
    }

    // MARK: - Cloud sign-in

    func cloudLogin(token: String, user: User) {
        KeychainHelper.save(token, key: "token")
        if let data = try? JSONEncoder().encode(user) {
            defaults.set(data, forKey: "current_user")
        }
        defaults.set(ServiceMode.cloud.rawValue, forKey: "service_mode")
        defaults.set(serverURL, forKey: "server_url")
        serviceMode = .cloud
        currentUser = user
        isLoggedIn = true
        Task {
            await APIClient.shared.setBaseURL(serverURL)
            await APIClient.shared.setToken(token)
        }
    }

    // MARK: - Local mode sign-in

    func localLogin(name: String) {
        localName = name.isEmpty ? L("app.localUser") : name
        defaults.set(localName, forKey: "local_name")
        defaults.set(ServiceMode.local.rawValue, forKey: "service_mode")
        defaults.set(true, forKey: "local_logged_in")
        serviceMode = .local
        isLoggedIn = true
        Task { await APIClient.shared.setBaseURL(serverURL) }
    }

    // MARK: - Sign out

    func logout() {
        KeychainHelper.delete(key: "token")
        defaults.removeObject(forKey: "current_user")
        defaults.set(false, forKey: "local_logged_in")
        currentUser = nil
        isLoggedIn = false
        Task { await APIClient.shared.setToken(nil) }
    }

    func updateServerURL(_ url: String) {
        serverURL = url
        defaults.set(url, forKey: "server_url")
        Task { await APIClient.shared.setBaseURL(url) }
    }
}
