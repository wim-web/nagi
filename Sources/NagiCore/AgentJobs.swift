import Foundation

/// AI エージェントのジョブ単位のリース（開始〜終了の間だけ有効）。
public struct AgentJobLease: Codable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public var expiresAt: Date
    public var createdAt: Date?

    public init(id: String, label: String, expiresAt: Date, createdAt: Date? = nil) {
        self.id = id
        self.label = label
        self.expiresAt = expiresAt
        self.createdAt = createdAt
    }

    public var isActive: Bool { expiresAt > Date() }
}

public enum AgentJobStore {
    /// リース用ディレクトリ（Application Support/Nagi/jobs）。
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Nagi/jobs", isDirectory: true)
    }

    public static func decode(_ data: Data) -> AgentJobLease? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(AgentJobLease.self, from: data)
    }

    public static func encode(_ lease: AgentJobLease) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(lease)
    }

    /// ディレクトリ内のリースを読み、期限内のものだけ返す。
    public static func loadActive(from directory: URL, now: Date) -> [AgentJobLease] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        var leases: [AgentJobLease] = []
        for url in urls where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url), var lease = decode(data) else { continue }
            if lease.id.isEmpty { lease.id = url.deletingPathExtension().lastPathComponent }
            if lease.expiresAt > now { leases.append(lease) }
        }
        return leases.sorted { $0.id < $1.id }
    }
}
