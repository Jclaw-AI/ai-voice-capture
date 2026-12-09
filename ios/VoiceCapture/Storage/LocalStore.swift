import Foundation

/// Local mode: persists recording files and metadata in the Documents directory
final class LocalStore {
    static let shared = LocalStore()

    private let metaURL: URL
    let recordingsDir: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        recordingsDir = docs.appendingPathComponent("Recordings", isDirectory: true)
        metaURL = docs.appendingPathComponent("local_recordings.json")
        try? FileManager.default.createDirectory(at: recordingsDir, withIntermediateDirectories: true)
    }

    func load() -> [LocalRecording] {
        guard let data = try? Data(contentsOf: metaURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([LocalRecording].self, from: data)) ?? []
    }

    func save(_ items: [LocalRecording]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(items) {
            try? data.write(to: metaURL)
        }
    }

    func add(_ item: LocalRecording) {
        var items = load()
        items.insert(item, at: 0)
        save(items)
    }

    func update(_ item: LocalRecording) {
        var items = load()
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx] = item
            save(items)
        }
    }

    func delete(_ item: LocalRecording) {
        var items = load()
        items.removeAll { $0.id == item.id }
        save(items)
        let fileURL = recordingsDir.appendingPathComponent(item.relativePath)
        try? FileManager.default.removeItem(at: fileURL)
    }

    func fileURL(for item: LocalRecording) -> URL {
        recordingsDir.appendingPathComponent(item.relativePath)
    }

    /// Imports an external audio file (keeping its extension) and returns the new local recording
    func importFile(from src: URL, duration: Double) -> LocalRecording? {
        let id = UUID().uuidString
        let ext = src.pathExtension.isEmpty ? "m4a" : src.pathExtension
        let dest = recordingsDir.appendingPathComponent("\(id).\(ext)")
        do {
            try FileManager.default.copyItem(at: src, to: dest)
        } catch {
            return nil
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path)
        let size = (attrs?[.size] as? Int) ?? 0
        let item = LocalRecording(id: id, fileName: src.lastPathComponent,
                                  relativePath: dest.lastPathComponent,
                                  duration: duration, fileSize: size,
                                  createdAt: Date(), source: "import")
        add(item)
        return item
    }

    /// Returns a new destination URL for a recording file
    func newRecordingURL() -> (id: String, url: URL, name: String) {
        let id = UUID().uuidString
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let name = "REC_\(df.string(from: Date())).m4a"
        let url = recordingsDir.appendingPathComponent(id + ".m4a")
        return (id, url, name)
    }
}
