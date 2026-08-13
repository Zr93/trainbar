import Foundation
import TrainBarCore

/// The durable representation of one terminal run.  Keeping the metric
/// history next to the snapshot means an archived run can be opened after the
/// process and its in-memory collection have gone away.
public struct ArchivedRunRecord: Codable, Hashable, Sendable, Identifiable {
    public let snapshot: TrainingRunSnapshot
    public let history: [String: [MetricPoint]]
    public let archivedAt: Date

    public var id: String { snapshot.runID }

    public init(
        snapshot: TrainingRunSnapshot,
        history: [String: [MetricPoint]] = [:],
        archivedAt: Date = Date()
    ) {
        self.snapshot = snapshot
        self.history = history
        self.archivedAt = archivedAt
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try values.decode(TrainingRunSnapshot.self, forKey: .snapshot)
        history = try values.decodeIfPresent(
            [String: [MetricPoint]].self,
            forKey: .history
        ) ?? [:]
        archivedAt = try values.decodeIfPresent(Date.self, forKey: .archivedAt)
            ?? snapshot.updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case snapshot, history, archivedAt
    }
}

/// Small JSON file store for completed, failed, and interrupted runs.
///
/// The decoder accepts both the current `{version, runs}` envelope and a
/// plain array so a hand-edited/early archive remains readable.  Writes use a
/// stable envelope and retain the newest 200 records.
public final class ArchiveStore: @unchecked Sendable {
    public static let maxRecords = 200

    public let url: URL

    public init(url: URL = ArchiveStore.defaultURL) {
        self.url = url
    }

    public static var defaultURL: URL {
        ConfigFileStore.defaultURL
            .deletingLastPathComponent()
            .appendingPathComponent("archive.json")
    }

    public func load() throws -> [ArchivedRunRecord] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(ArchivePayload.self, from: data) {
            return Self.limited(payload.runs)
        }
        return Self.limited(try decoder.decode([ArchivedRunRecord].self, from: data))
    }

    public func save(_ records: [ArchivedRunRecord]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let payload = ArchivePayload(runs: Self.limited(records))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(payload).write(to: url, options: .atomic)
    }

    public func clear() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static func limited(_ records: [ArchivedRunRecord]) -> [ArchivedRunRecord] {
        var newestByID: [String: ArchivedRunRecord] = [:]
        for record in records { newestByID[record.id] = record }
        return newestByID.values
            .sorted { left, right in
                if left.archivedAt != right.archivedAt {
                    return left.archivedAt > right.archivedAt
                }
                return left.id < right.id
            }
            .prefix(maxRecords)
            .map { $0 }
    }
}

private struct ArchivePayload: Codable {
    let version: Int
    let runs: [ArchivedRunRecord]

    init(runs: [ArchivedRunRecord], version: Int = 1) {
        self.version = version
        self.runs = runs
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
        runs = try values.decodeIfPresent([ArchivedRunRecord].self, forKey: .runs) ?? []
    }

    private enum CodingKeys: String, CodingKey { case version, runs }
}
