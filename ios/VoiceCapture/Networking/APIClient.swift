import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case server(String)
    case decoding(String)
    case unauthorized
    case noToken
    case underlying(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server address"
        case .server(let msg): return msg
        case .decoding(let msg): return "Failed to parse response: \(msg)"
        case .unauthorized: return "Session expired, please sign in again"
        case .noToken: return "Not signed in"
        case .underlying(let err): return err.localizedDescription
        }
    }
}

/// Backend API client (cloud mode)
actor APIClient {
    static let shared = APIClient()

    /// Server address; set from AppState (login screen / settings).
    var baseURL: String = AppConfig.defaultServerURL

    private var token: String?

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        config.waitsForConnectivity = true
        return URLSession(configuration: config)
    }()

    private lazy var decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            if let date = APIClient.isoFormatter.date(from: str) { return date }
            if let date = APIClient.isoFormatterNoFrac.date(from: str) { return date }
            // Date only
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            if let date = df.date(from: str) { return date }
            return Date()
        }
        return d
    }()

    static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static let isoFormatterNoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    func setBaseURL(_ url: String) {
        baseURL = url
    }

    func setToken(_ token: String?) {
        self.token = token
    }

    // MARK: - Auth

    func register(email: String, username: String, password: String) async throws -> TokenResponse {
        let body = ["email": email, "username": username, "password": password]
        return try await post("/api/v1/auth/register", json: body, authed: false)
    }

    func login(email: String, password: String) async throws -> TokenResponse {
        let body = ["email": email, "password": password]
        return try await post("/api/v1/auth/login", json: body, authed: false)
    }

    func me() async throws -> User {
        return try await get("/api/v1/auth/me")
    }

    // MARK: - Recordings

    func listRecordings(page: Int = 1, size: Int = 50) async throws -> [Recording] {
        struct ListResp: Codable { let total: Int; let items: [Recording] }
        let resp: ListResp = try await get("/api/v1/recordings/?page=\(page)&size=\(size)")
        return resp.items
    }

    func getRecording(id: String) async throws -> Recording {
        return try await get("/api/v1/recordings/\(id)")
    }

    /// Sets speaker names, e.g. {"1": "Alice"}; an empty string clears the name
    @discardableResult
    func setSpeakerLabels(recordingId: String, labels: [String: String]) async throws -> Recording {
        let payload = try JSONSerialization.data(withJSONObject: ["labels": labels])
        let data = try await request(path: "/api/v1/recordings/\(recordingId)/speakers",
                                     method: "PUT", body: payload,
                                     contentType: "application/json", authed: true)
        return try decoder.decode(Recording.self, from: data)
    }

    func getAnalysis(recordingId: String) async throws -> Analysis {
        return try await get("/api/v1/analysis/recording/\(recordingId)")
    }

    /// Re-runs transcription and analysis (lets older recordings pick up newer fields such as per-sentence timestamps and commitments)
    @discardableResult
    func reanalyze(recordingId: String) async throws -> Recording {
        let data = try await request(path: "/api/v1/recordings/\(recordingId)/reanalyze", method: "POST", body: nil, contentType: nil, authed: true)
        return try decoder.decode(Recording.self, from: data)
    }

    /// Insight feedback (thumbs up / down)
    func submitFeedback(itemKey: String, vote: String) async {
        let b = try? JSONSerialization.data(withJSONObject: ["item_key": itemKey, "vote": vote])
        _ = try? await request(path: "/api/v1/insights/feedback", method: "POST", body: b, contentType: "application/json", authed: true)
    }

    // MARK: - Voiceprints / people
    struct VoiceProfile: Codable, Identifiable {
        let id: String
        let name: String
        let sampleCount: Int
        let hasSample: Bool
        enum CodingKeys: String, CodingKey {
            case id, name
            case sampleCount = "sample_count"
            case hasSample = "has_sample"
        }
    }
    func getVoiceProfiles() async throws -> [VoiceProfile] {
        struct Resp: Codable { let items: [VoiceProfile] }
        let r: Resp = try await get("/api/v1/voiceprints")
        return r.items
    }
    func renameVoiceProfile(id: String, name: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["name": name])
        _ = try await request(path: "/api/v1/voiceprints/\(id)", method: "PUT", body: body, contentType: "application/json", authed: true)
    }
    func deleteVoiceProfile(id: String) async throws {
        _ = try await request(path: "/api/v1/voiceprints/\(id)", method: "DELETE", body: nil, contentType: nil, authed: true)
    }
    /// Merges person `id` into `into` (fixes a misidentified duplicate)
    func mergeVoiceProfile(id: String, into: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["into": into])
        _ = try await request(path: "/api/v1/voiceprints/\(id)/merge", method: "POST", body: body, contentType: "application/json", authed: true)
    }
    /// Downloads a person's sample audio to a temp file and returns its local URL (for AVAudioPlayer)
    func downloadVoiceSample(id: String) async throws -> URL {
        let data = try await request(path: "/api/v1/voiceprints/\(id)/sample", method: "GET", body: nil, contentType: nil, authed: true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vp_\(id).wav")
        try data.write(to: url)
        return url
    }

    func deleteRecording(id: String) async throws {
        _ = try await request(path: "/api/v1/recordings/\(id)", method: "DELETE", body: nil, contentType: nil, authed: true)
    }

    /// Uploads a recording file (multipart)
    func uploadRecording(fileURL: URL, recordedAt: Date?, deviceFileId: String? = nil, scene: String? = nil, source: String? = nil) async throws -> Recording {
        guard let token = token else { throw APIError.noToken }
        // Device file ID, recorded time, scene and source go in the query string (the backend reads them from there)
        var comps = URLComponents(string: baseURL + "/api/v1/recordings/upload")
        var items: [URLQueryItem] = []
        if let recordedAt = recordedAt { items.append(URLQueryItem(name: "recorded_at", value: APIClient.isoFormatter.string(from: recordedAt))) }
        if let deviceFileId = deviceFileId { items.append(URLQueryItem(name: "device_file_id", value: deviceFileId)) }
        if let scene = scene { items.append(URLQueryItem(name: "scene", value: scene)) }
        if let source = source { items.append(URLQueryItem(name: "source", value: source)) }
        if !items.isEmpty { comps?.queryItems = items }
        guard let url = comps?.url else { throw APIError.invalidURL }

        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent
        let mime = mimeType(for: fileURL.pathExtension)

        var data = Data()
        func append(_ s: String) { data.append(s.data(using: .utf8)!) }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        data.append(fileData)
        append("\r\n")
        append("--\(boundary)--\r\n")

        let (respData, resp) = try await session.upload(for: req, from: data)
        try Self.checkStatus(resp, data: respData)
        do {
            return try decoder.decode(Recording.self, from: respData)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }

    func downloadURL(for recordingId: String) -> URL? {
        return URL(string: baseURL + "/api/v1/recordings/\(recordingId)/download")
    }

    // MARK: - Recording sources (external devices)

    struct DeviceInfo: Codable, Identifiable {
        let id: String
        let deviceName: String
        let deviceUuid: String
        let lastSyncAt: Date?
        enum CodingKeys: String, CodingKey {
            case id
            case deviceName = "device_name"
            case deviceUuid = "device_uuid"
            case lastSyncAt = "last_sync_at"
        }
    }

    struct DeviceTokenResp: Codable {
        let accessToken: String
        let expiresInDays: Int
        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case expiresInDays = "expires_in_days"
        }
    }

    /// Devices that have uploaded through POST /api/v1/ingest.
    func listDevices() async throws -> [DeviceInfo] {
        try await get("/api/v1/devices/")
    }

    /// Long-lived token for an external device adapter.
    func createDeviceToken(name: String) async throws -> DeviceTokenResp {
        let q = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "device"
        return try await post("/api/v1/auth/device-token?name=\(q)", json: [:], authed: true)
    }

    var ingestURL: String { baseURL + "/api/v1/ingest" }

    // MARK: - AI insights

    struct Person: Codable, Identifiable, Hashable { var id: String { name }; let name: String; let count: Int }
    struct PeopleResp: Codable { let people: [Person] }
    struct TodoItem: Codable, Identifiable { var id: String { key }
        let key: String; let content: String; let assignee: String?; let deadline: String?
        let dueISO: String?; let recordingId: String?; var done: Bool
        let recordingTitle: String?; let recordingTime: Date?; let scene: String?
        enum CodingKeys: String, CodingKey {
            case key, content, assignee, deadline, done, scene
            case dueISO = "due_iso"; case recordingId = "recording_id"
            case recordingTitle = "recording_title"; case recordingTime = "recording_time"
        }
    }
    struct TodosResp: Codable { let todos: [TodoItem] }
    struct PortraitResp: Codable { let portrait: String?; let topTags: [String]?; let basedOn: Int
        enum CodingKeys: String, CodingKey { case portrait; case topTags = "top_tags"; case basedOn = "based_on" } }

    func insightsPeople() async throws -> [Person] {
        let r: PeopleResp = try await get("/api/v1/insights/people"); return r.people
    }
    func insightsTodos() async throws -> [TodoItem] {
        let r: TodosResp = try await get("/api/v1/insights/todos"); return r.todos
    }
    func insightsPortrait() async throws -> PortraitResp {
        return try await get("/api/v1/insights/portrait")
    }

    // Ask my recordings
    struct AskSource: Codable, Identifiable { var id: String { recordingId }
        let n: Int; let recordingId: String; let title: String; let time: String?
        enum CodingKeys: String, CodingKey { case n, title, time; case recordingId = "recording_id" }
    }
    struct AskResponse: Codable { let answer: String; let sources: [AskSource] }
    func askRecordings(question: String) async throws -> AskResponse {
        let body = try JSONSerialization.data(withJSONObject: ["question": question])
        let data = try await request(path: "/api/v1/insights/ask", method: "POST", body: body, contentType: "application/json", authed: true)
        return try decoder.decode(AskResponse.self, from: data)
    }

    // Person timeline
    struct PersonItem: Codable, Identifiable { var id: String { recordingId }
        let recordingId: String; let title: String; let time: String?; let summary: String?
        enum CodingKeys: String, CodingKey { case title, time, summary; case recordingId = "recording_id" } }
    struct PersonTimeline: Codable { let name: String; let count: Int?; let items: [PersonItem] }
    func personTimeline(name: String) async throws -> PersonTimeline {
        let enc = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        return try await get("/api/v1/insights/person?name=\(enc)")
    }

    // Briefing
    struct Digest: Codable { let recordingCount: Int; let pendingTodos: Int; let topTags: [String]; let topPeople: [String]; let narrative: String?
        enum CodingKeys: String, CodingKey { case recordingCount = "recording_count"; case pendingTodos = "pending_todos"; case topTags = "top_tags"; case topPeople = "top_people"; case narrative } }
    func digest() async throws -> Digest { try await get("/api/v1/insights/digest") }

    // Personal vocabulary
    struct GlossaryItem: Codable, Identifiable { let id: String; let wrong: String; let right: String }
    func glossaryList() async throws -> [GlossaryItem] { try await get("/api/v1/glossary") }
    func glossaryAdd(wrong: String, right: String) async throws {
        let b = try JSONSerialization.data(withJSONObject: ["wrong": wrong, "right": right])
        _ = try await request(path: "/api/v1/glossary", method: "POST", body: b, contentType: "application/json", authed: true)
    }
    func glossaryDelete(id: String) async throws {
        _ = try await request(path: "/api/v1/glossary/\(id)", method: "DELETE", body: nil, contentType: nil, authed: true)
    }

    // Transcript corrections
    @discardableResult
    func updateTranscript(recordingId: String, transcript: String) async throws -> Recording {
        let b = try JSONSerialization.data(withJSONObject: ["transcript": transcript])
        let data = try await request(path: "/api/v1/recordings/\(recordingId)/transcript", method: "PUT", body: b, contentType: "application/json", authed: true)
        return try decoder.decode(Recording.self, from: data)
    }
    func toggleTodo(key: String, done: Bool) async {
        _ = try? await post("/api/v1/insights/todos/toggle", json: ["key": key, "done": done], authed: true) as EmptyResp
    }
    struct EmptyResp: Codable { let ok: Bool? }

    /// Reports a completed sync (updates last sync time, battery and firmware)
    func reportSync(deviceId: String, syncedCount: Int, battery: String?, firmware: String?) async {
        guard token != nil else { return }
        var q = "synced_file_count=\(syncedCount)"
        if let b = battery, let enc = b.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { q += "&battery_level=\(enc)" }
        if let f = firmware, let enc = f.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { q += "&firmware_version=\(enc)" }
        _ = try? await request(path: "/api/v1/devices/\(deviceId)/sync-complete?\(q)", method: "POST", body: nil, contentType: nil, authed: true)
    }

    /// One-shot analysis (local mode): upload audio -> transcribe + analyze -> return. Nothing is stored server-side; no sign-in required.
    struct OneshotResult: Codable {
        let transcript: String?
        let insight: String?
        let summary: String?
        let keyPoints: [String]
        let actionItems: [ActionItem]
        let tags: [String]
        let reminders: [Reminder]
        let sentiment: String?
        let importance: Int?
        enum CodingKeys: String, CodingKey {
            case transcript, insight, summary
            case keyPoints = "key_points"
            case actionItems = "action_items"
            case tags, reminders, sentiment, importance
        }
    }

    func analyzeOneshot(fileURL: URL) async throws -> OneshotResult {
        guard let url = URL(string: baseURL + "/api/v1/analysis/oneshot") else { throw APIError.invalidURL }
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent
        let mime = mimeType(for: fileURL.pathExtension)
        var data = Data()
        func append(_ s: String) { data.append(s.data(using: .utf8)!) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        data.append(fileData)
        append("\r\n--\(boundary)--\r\n")

        let (respData, resp) = try await session.upload(for: req, from: data)
        try Self.checkStatus(resp, data: respData)
        do { return try decoder.decode(OneshotResult.self, from: respData) }
        catch { throw APIError.decoding(error.localizedDescription) }
    }

    // MARK: - Legal (public, no auth)

    struct LegalDoc: Codable { let slug: String; let title: String; let content: String }
    func legalDoc(_ slug: String) async throws -> LegalDoc {
        guard let url = URL(string: baseURL + "/api/v1/legal/\(slug)") else { throw APIError.invalidURL }
        let (data, resp) = try await session.data(from: url)
        try Self.checkStatus(resp, data: data)
        do { return try decoder.decode(LegalDoc.self, from: data) } catch { throw APIError.decoding(error.localizedDescription) }
    }

    // MARK: - Generic

    private func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await request(path: path, method: "GET", body: nil, contentType: nil, authed: true)
        do { return try decoder.decode(T.self, from: data) }
        catch { throw APIError.decoding(error.localizedDescription) }
    }

    private func post<T: Decodable>(_ path: String, json: [String: Any], authed: Bool) async throws -> T {
        let body = try JSONSerialization.data(withJSONObject: json)
        let data = try await request(path: path, method: "POST", body: body, contentType: "application/json", authed: authed)
        do { return try decoder.decode(T.self, from: data) }
        catch { throw APIError.decoding(error.localizedDescription) }
    }

    private func request(path: String, method: String, body: Data?, contentType: String?, authed: Bool) async throws -> Data {
        guard let url = URL(string: baseURL + path) else { throw APIError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let contentType = contentType {
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if authed {
            guard let token = token else { throw APIError.noToken }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        do {
            let (data, resp) = try await session.data(for: req)
            try Self.checkStatus(resp, data: data)
            return data
        } catch let err as APIError {
            throw err
        } catch {
            throw APIError.underlying(error)
        }
    }

    private static func checkStatus(_ resp: URLResponse, data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        if http.statusCode == 401 { throw APIError.unauthorized }
        if !(200...299).contains(http.statusCode) {
            // Try to parse {"detail": "..."}
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let detail = obj["detail"] as? String {
                    throw APIError.server(detail)
                }
                if let detail = obj["detail"] as? [[String: Any]],
                   let first = detail.first, let msg = first["msg"] as? String {
                    throw APIError.server(msg)
                }
            }
            throw APIError.server("Request failed (\(http.statusCode))")
        }
    }

    private func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "m4a", "aac": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "opus", "ogg": return "audio/ogg"
        case "flac": return "audio/flac"
        default: return "application/octet-stream"
        }
    }
}
