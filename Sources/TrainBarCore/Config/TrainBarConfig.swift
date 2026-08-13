import Foundation

public struct TrainBarConfig: Codable, Hashable, Sendable {
    public var appearance: AppearanceConfig
    public var discovery: DiscoveryConfig
    public var monitoring: MonitoringConfig
    public var customAdapters: [CustomAdapterConfig]

    public init(
        appearance: AppearanceConfig = .default,
        discovery: DiscoveryConfig = .default,
        monitoring: MonitoringConfig = .default,
        customAdapters: [CustomAdapterConfig] = []
    ) {
        self.appearance = appearance
        self.discovery = discovery
        self.monitoring = monitoring
        self.customAdapters = customAdapters
    }

    public static let `default` = TrainBarConfig()

    private enum CodingKeys: CodingKey {
        case appearance, discovery, monitoring, customAdapters
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        appearance = try values.decodeIfPresent(AppearanceConfig.self, forKey: .appearance) ?? .default
        discovery = try values.decodeIfPresent(DiscoveryConfig.self, forKey: .discovery) ?? .default
        monitoring = try values.decodeIfPresent(MonitoringConfig.self, forKey: .monitoring) ?? .default
        customAdapters = try values.decodeIfPresent([CustomAdapterConfig].self, forKey: .customAdapters) ?? []
    }
}

public struct AppearanceConfig: Codable, Hashable, Sendable {
    /// UI language. Supported values are `system`, `zh-Hans`, and `en`.
    /// Unknown values are retained for forward compatibility and resolved by
    /// `TrainBarStrings` as the system language.
    public var language: String
    public var theme: String
    public var accentHex: String
    public var glassOpacity: Double
    public var menuBarMode: String
    public var showResourceBar: Bool
    public var showCPU: Bool
    public var showGPU: Bool
    public var showMemory: Bool
    /// Show the hottest available Apple Silicon chip sensor in the fixed
    /// resource strip. Unsupported hardware reports an unavailable value.
    public var showTemperature: Bool
    /// Per-card resource modules are independent from the fixed system strip.
    /// This lets a pinned run stay compact without hiding system-wide status.
    public var cardShowCPU: Bool
    public var cardShowGPU: Bool
    public var cardShowMemory: Bool
    public var cardShowProgress: Bool
    public var cardShowTimeline: Bool
    public var cardShowEvidence: Bool
    public var showSpeed: Bool
    public var pinnedMetrics: [String]
    /// Process-only run IDs that the user promoted into the primary group.
    /// These fields are optional in older files and default to an empty list.
    public var pinnedObservedRunIDs: [String]
    /// Stable user-controlled ordering for primary runs.
    public var primaryRunOrder: [String]

    public init(
        language: String = "system",
        theme: String = "midnight",
        accentHex: String = "#73BDF5",
        glassOpacity: Double = 0.68,
        menuBarMode: String = "countAndProgress",
        showResourceBar: Bool = true,
        showCPU: Bool = true,
        showGPU: Bool = true,
        showMemory: Bool = true,
        showTemperature: Bool = true,
        cardShowCPU: Bool = true,
        cardShowGPU: Bool = false,
        cardShowMemory: Bool = false,
        cardShowProgress: Bool = true,
        cardShowTimeline: Bool = true,
        cardShowEvidence: Bool = true,
        showSpeed: Bool = true,
        pinnedMetrics: [String] = ["episodic_return", "reward", "loss", "sps"],
        pinnedObservedRunIDs: [String] = [],
        primaryRunOrder: [String] = []
    ) {
        self.language = language
        self.theme = theme
        self.accentHex = accentHex
        self.glassOpacity = glassOpacity
        self.menuBarMode = menuBarMode
        self.showResourceBar = showResourceBar
        self.showCPU = showCPU
        self.showGPU = showGPU
        self.showMemory = showMemory
        self.showTemperature = showTemperature
        self.cardShowCPU = cardShowCPU
        self.cardShowGPU = cardShowGPU
        self.cardShowMemory = cardShowMemory
        self.cardShowProgress = cardShowProgress
        self.cardShowTimeline = cardShowTimeline
        self.cardShowEvidence = cardShowEvidence
        self.showSpeed = showSpeed
        self.pinnedMetrics = pinnedMetrics
        self.pinnedObservedRunIDs = pinnedObservedRunIDs
        self.primaryRunOrder = primaryRunOrder
    }

    public static let `default` = AppearanceConfig()

    private enum CodingKeys: CodingKey {
        case language, theme, accentHex, glassOpacity, menuBarMode
        case showResourceBar, showCPU, showGPU, showMemory, showTemperature
        case cardShowCPU, cardShowGPU, cardShowMemory
        case cardShowProgress, cardShowTimeline, cardShowEvidence
        case showSpeed, pinnedMetrics
        case pinnedObservedRunIDs, primaryRunOrder
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppearanceConfig.default
        language = try values.decodeIfPresent(String.self, forKey: .language) ?? defaults.language
        theme = try values.decodeIfPresent(String.self, forKey: .theme) ?? defaults.theme
        accentHex = try values.decodeIfPresent(String.self, forKey: .accentHex) ?? defaults.accentHex
        glassOpacity = try values.decodeIfPresent(Double.self, forKey: .glassOpacity) ?? defaults.glassOpacity
        menuBarMode = try values.decodeIfPresent(String.self, forKey: .menuBarMode) ?? defaults.menuBarMode
        showResourceBar = try values.decodeIfPresent(Bool.self, forKey: .showResourceBar) ?? defaults.showResourceBar
        showCPU = try values.decodeIfPresent(Bool.self, forKey: .showCPU) ?? defaults.showCPU
        showGPU = try values.decodeIfPresent(Bool.self, forKey: .showGPU) ?? defaults.showGPU
        showMemory = try values.decodeIfPresent(Bool.self, forKey: .showMemory) ?? defaults.showMemory
        showTemperature = try values.decodeIfPresent(Bool.self, forKey: .showTemperature) ?? defaults.showTemperature
        cardShowCPU = try values.decodeIfPresent(Bool.self, forKey: .cardShowCPU) ?? defaults.cardShowCPU
        cardShowGPU = try values.decodeIfPresent(Bool.self, forKey: .cardShowGPU) ?? defaults.cardShowGPU
        cardShowMemory = try values.decodeIfPresent(Bool.self, forKey: .cardShowMemory) ?? defaults.cardShowMemory
        cardShowProgress = try values.decodeIfPresent(Bool.self, forKey: .cardShowProgress) ?? defaults.cardShowProgress
        cardShowTimeline = try values.decodeIfPresent(Bool.self, forKey: .cardShowTimeline) ?? defaults.cardShowTimeline
        cardShowEvidence = try values.decodeIfPresent(Bool.self, forKey: .cardShowEvidence) ?? defaults.cardShowEvidence
        showSpeed = try values.decodeIfPresent(Bool.self, forKey: .showSpeed) ?? defaults.showSpeed
        pinnedMetrics = try values.decodeIfPresent([String].self, forKey: .pinnedMetrics) ?? defaults.pinnedMetrics
        pinnedObservedRunIDs = try values.decodeIfPresent([String].self, forKey: .pinnedObservedRunIDs) ?? defaults.pinnedObservedRunIDs
        primaryRunOrder = try values.decodeIfPresent([String].self, forKey: .primaryRunOrder) ?? defaults.primaryRunOrder
    }
}

public struct DiscoveryConfig: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var scanIntervalSeconds: Double
    public var includePatterns: [String]
    public var excludePatterns: [String]
    public var ignoreJupyter: Bool
    public var groupChildProcesses: Bool

    public init(
        enabled: Bool = true,
        scanIntervalSeconds: Double = 4,
        includePatterns: [String] = [],
        excludePatterns: [String] = [],
        ignoreJupyter: Bool = true,
        groupChildProcesses: Bool = true
    ) {
        self.enabled = enabled
        self.scanIntervalSeconds = scanIntervalSeconds
        self.includePatterns = includePatterns
        self.excludePatterns = excludePatterns
        self.ignoreJupyter = ignoreJupyter
        self.groupChildProcesses = groupChildProcesses
    }

    public static let `default` = DiscoveryConfig()

    private enum CodingKeys: CodingKey {
        case enabled, scanIntervalSeconds, includePatterns, excludePatterns
        case ignoreJupyter, groupChildProcesses
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = DiscoveryConfig.default
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? defaults.enabled
        scanIntervalSeconds = try values.decodeIfPresent(Double.self, forKey: .scanIntervalSeconds) ?? defaults.scanIntervalSeconds
        includePatterns = try values.decodeIfPresent([String].self, forKey: .includePatterns) ?? defaults.includePatterns
        excludePatterns = try values.decodeIfPresent([String].self, forKey: .excludePatterns) ?? defaults.excludePatterns
        ignoreJupyter = try values.decodeIfPresent(Bool.self, forKey: .ignoreJupyter) ?? defaults.ignoreJupyter
        groupChildProcesses = try values.decodeIfPresent(Bool.self, forKey: .groupChildProcesses) ?? defaults.groupChildProcesses
    }
}

public struct MonitoringConfig: Codable, Hashable, Sendable {
    public var socketPath: String
    public var staleAfterSeconds: Double
    public var historyPointLimit: Int
    public var tensorBoardEnabled: Bool
    public var keepCompletedRuns: Bool
    /// Enable the lightweight host-resource sampler used by the pinned bar.
    /// Older config files omit this key and therefore default to enabled.
    public var systemResourcesEnabled: Bool

    public init(
        socketPath: String = "~/Library/Application Support/TrainBar/trainbar.sock",
        staleAfterSeconds: Double = 90,
        historyPointLimit: Int = 600,
        tensorBoardEnabled: Bool = true,
        keepCompletedRuns: Bool = true,
        systemResourcesEnabled: Bool = true
    ) {
        self.socketPath = socketPath
        self.staleAfterSeconds = staleAfterSeconds
        self.historyPointLimit = historyPointLimit
        self.tensorBoardEnabled = tensorBoardEnabled
        self.keepCompletedRuns = keepCompletedRuns
        self.systemResourcesEnabled = systemResourcesEnabled
    }

    public static let `default` = MonitoringConfig()

    private enum CodingKeys: CodingKey {
        case socketPath, staleAfterSeconds, historyPointLimit
        case tensorBoardEnabled, keepCompletedRuns, systemResourcesEnabled
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = MonitoringConfig.default
        socketPath = try values.decodeIfPresent(String.self, forKey: .socketPath) ?? defaults.socketPath
        staleAfterSeconds = try values.decodeIfPresent(Double.self, forKey: .staleAfterSeconds) ?? defaults.staleAfterSeconds
        historyPointLimit = try values.decodeIfPresent(Int.self, forKey: .historyPointLimit) ?? defaults.historyPointLimit
        tensorBoardEnabled = try values.decodeIfPresent(Bool.self, forKey: .tensorBoardEnabled) ?? defaults.tensorBoardEnabled
        keepCompletedRuns = try values.decodeIfPresent(Bool.self, forKey: .keepCompletedRuns) ?? defaults.keepCompletedRuns
        systemResourcesEnabled = try values.decodeIfPresent(Bool.self, forKey: .systemResourcesEnabled) ?? defaults.systemResourcesEnabled
    }
}

public struct CustomAdapterConfig: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var displayName: String
    public var enabled: Bool
    public var commandPattern: String
    public var totalArgument: String?
    public var logDirectoryArgument: String?
    public var metricAliases: [String: String]

    public init(
        id: String,
        displayName: String,
        enabled: Bool = true,
        commandPattern: String,
        totalArgument: String? = nil,
        logDirectoryArgument: String? = nil,
        metricAliases: [String: String] = [:]
    ) {
        self.id = id
        self.displayName = displayName
        self.enabled = enabled
        self.commandPattern = commandPattern
        self.totalArgument = totalArgument
        self.logDirectoryArgument = logDirectoryArgument
        self.metricAliases = metricAliases
    }
}
