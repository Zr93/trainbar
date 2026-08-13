import Foundation

public struct ConfigFileStore: Sendable {
    public let url: URL

    public init(url: URL = ConfigFileStore.defaultURL) {
        self.url = url
    }

    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TrainBar", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public func loadOrCreate() throws -> TrainBarConfig {
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(TrainBarConfig.self, from: data)
        }
        let config = TrainBarConfig.default
        try save(config)
        return config
    }

    public func save(_ config: TrainBarConfig) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        try data.write(to: url, options: .atomic)
    }

    public static func expandTilde(_ path: String) -> String {
        guard path == "~" || path.hasPrefix("~/") else { return path }
        return FileManager.default.homeDirectoryForCurrentUser.path
            + path.dropFirst()
    }
}
