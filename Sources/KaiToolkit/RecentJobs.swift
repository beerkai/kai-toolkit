import Foundation

struct RecentJob: Codable, Identifiable, Equatable {
    var id: UUID
    var tool: String
    var summary: String
    var date: Date
    var succeeded: Bool
}

/// Son 20 işin özeti. Application Support içinde JSON.
@MainActor
final class RecentJobs: ObservableObject {
    static let shared = RecentJobs()
    @Published private(set) var items: [RecentJob] = []

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("KaiToolkit/recent-jobs.json")
    }

    private init() { items = Self.read(from: fileURL) }

    func record(tool: String, summary: String, succeeded: Bool) {
        items.insert(RecentJob(id: UUID(), tool: tool, summary: summary, date: Date(), succeeded: succeeded), at: 0)
        if items.count > 20 { items.removeLast(items.count - 20) }
        let folder = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static func read(from url: URL) -> [RecentJob] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([RecentJob].self, from: data) else { return [] }
        return Array(decoded.prefix(20))
    }
}
