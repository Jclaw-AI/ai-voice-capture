import Foundation

// MARK: - Service Mode

enum ServiceMode: String, Codable, CaseIterable {
    case cloud   // Cloud: recordings are uploaded for AI analysis
    case local   // Local: recordings stay on device

    @MainActor
    var title: String {
        switch self {
        case .cloud: return L("mode.cloud.title")
        case .local: return L("mode.local.title")
        }
    }

    @MainActor
    var subtitle: String {
        switch self {
        case .cloud: return L("mode.cloud.subtitle")
        case .local: return L("mode.local.subtitle")
        }
    }

    var icon: String {
        switch self {
        case .cloud: return "cloud.fill"
        case .local: return "iphone"
        }
    }
}

// MARK: - User

struct User: Codable, Identifiable {
    let id: String
    let email: String
    let username: String
    let plan: String
    let isActive: Bool
    let aiQuotaUsed: Int
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, email, username, plan
        case isActive = "is_active"
        case aiQuotaUsed = "ai_quota_used"
        case createdAt = "created_at"
    }
}

struct TokenResponse: Codable {
    let accessToken: String
    let tokenType: String
    let user: User

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case user
    }
}

// MARK: - Recording (server response / shared with local)

struct Recording: Codable, Identifiable {
    let id: String
    var fileName: String
    var fileSize: Int
    var duration: Double
    var format: String
    var status: String
    var syncSource: String
    var deviceFileId: String?
    var recordedAt: Date?
    var transcript: String?
    var segments: [VoiceSegment]?
    var transcriptSentences: [TranscriptSentence]?
    var speakerLabels: [String: String]?   // {"1": "Alice", "2": "Bob"}
    var autoSpeakers: [String]?            // Speaker numbers guessed by AI voiceprint matching, not yet confirmed
    var isFavorite: Bool
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case fileName = "file_name"
        case fileSize = "file_size"
        case duration, format, status
        case syncSource = "sync_source"
        case deviceFileId = "device_file_id"
        case recordedAt = "recorded_at"
        case transcript, segments
        case transcriptSentences = "transcript_sentences"
        case speakerLabels = "speaker_labels"
        case autoSpeakers = "auto_speakers"
        case isFavorite = "is_favorite"
        case createdAt = "created_at"
    }
}

struct VoiceSegment: Codable, Hashable {
    let start: Double
    let end: Double
}

struct TranscriptSentence: Codable, Hashable, Identifiable {
    var id: String { "\(start)-\(text.prefix(8))" }
    let text: String
    let start: Double
    let end: Double
    let speaker: Int?
}

// MARK: - Analysis

struct ActionItem: Codable, Identifiable {
    var id: String { text + (assignee ?? "") + (deadline ?? "") }
    let text: String        // Accepts task / content
    let assignee: String?
    let deadline: String?   // Accepts due / deadline / due_time

    enum CodingKeys: String, CodingKey {
        case task, content, assignee, due, deadline, due_time
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String? {
            (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil
        }
        text = str(.content) ?? str(.task) ?? ""
        assignee = str(.assignee)
        deadline = str(.deadline) ?? str(.due) ?? str(.due_time)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(text, forKey: .content)
        try c.encodeIfPresent(assignee, forKey: .assignee)
        try c.encodeIfPresent(deadline, forKey: .deadline)
    }

    var displayText: String {
        var parts: [String] = [text]
        if let a = assignee, !a.isEmpty { parts.append("（\(a)）") }
        if let d = deadline, !d.isEmpty { parts.append("· \(d)") }
        return parts.joined(separator: " ")
    }
}

struct Reminder: Codable, Identifiable {
    var id: String { text + (time ?? "") }
    let text: String      // Accepts content
    let time: String?     // Accepts time / due_time

    enum CodingKeys: String, CodingKey {
        case content, text, time, due_time
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String? {
            (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil
        }
        text = str(.content) ?? str(.text) ?? ""
        time = str(.time) ?? str(.due_time)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(text, forKey: .content)
        try c.encodeIfPresent(time, forKey: .time)
    }

    var displayText: String {
        var parts: [String] = [text]
        if let t = time, !t.isEmpty { parts.append("· \(t)") }
        return parts.joined(separator: " ")
    }
}

struct Analysis: Codable {
    let id: String
    let recordingId: String
    let insight: String?
    let summary: String?
    let keyPoints: [String]
    let actionItems: [ActionItem]
    let tags: [String]
    let category: String?
    let peopleMentioned: [String]
    let placesMentioned: [String]
    let keyNumbers: [String]
    let risks: [String]
    let reminders: [Reminder]
    var commitments: [Commitment] = []
    let sentiment: String?
    let importance: Int
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case recordingId = "recording_id"
        case insight
        case summary
        case keyPoints = "key_points"
        case actionItems = "action_items"
        case tags, category
        case peopleMentioned = "people_mentioned"
        case placesMentioned = "places_mentioned"
        case keyNumbers = "key_numbers"
        case risks, reminders, commitments, sentiment, importance, status
    }
}

struct Commitment: Codable, Hashable, Identifiable {
    var id: String { (who ?? "") + content }
    let who: String?
    let to: String?
    let content: String
    let dueISO: String?
    enum CodingKeys: String, CodingKey { case who, to, content; case dueISO = "due_iso" }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        who = try? c.decodeIfPresent(String.self, forKey: .who)
        to = try? c.decodeIfPresent(String.self, forKey: .to)
        content = (try? c.decodeIfPresent(String.self, forKey: .content)) ?? ""
        dueISO = try? c.decodeIfPresent(String.self, forKey: .dueISO)
    }
}

// MARK: - Local Recording (local-mode persistence)

struct LocalRecording: Codable, Identifiable {
    let id: String
    var fileName: String
    var relativePath: String   // File name relative to Documents
    var duration: Double
    var fileSize: Int
    var createdAt: Date
    var source: String = "app"   // app (recorded on device) / import (imported)

    /// Recording id returned by the server after upload (nil in local mode)
    var remoteId: String?

    /// Local mode: result of the one-shot API analysis (persisted locally)
    var transcript: String?
    var localAnalysis: LocalAnalysis?
}

/// Local-mode one-shot analysis result (response of /analysis/oneshot)
struct LocalAnalysis: Codable {
    var insight: String?
    var summary: String?
    var keyPoints: [String]
    var actionItems: [ActionItem]
    var tags: [String]
    var reminders: [Reminder]
    var sentiment: String?
    var importance: Int

    enum CodingKeys: String, CodingKey {
        case insight, summary
        case keyPoints = "key_points"
        case actionItems = "action_items"
        case tags, reminders, sentiment, importance
    }
}
