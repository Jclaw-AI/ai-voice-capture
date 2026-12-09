import Foundation

/// Build-time configuration. Set DEFAULT_SERVER_URL in the target's build settings
/// (or edit Info.plist) to point the app at your own server.
enum AppConfig {
    static var defaultServerURL: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "DefaultServerURL") as? String ?? ""
        return v.isEmpty ? "http://localhost:8090" : v
    }
}
