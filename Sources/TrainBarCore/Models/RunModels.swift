import Foundation

public enum RunEvidence: String, Codable, CaseIterable, Sendable {
    case process
    case inferred
    case exact

    public var displayName: String {
        switch self {
        case .process: "PROCESS"
        case .inferred: "INFERRED"
        case .exact: "EXACT"
        }
    }
}

public enum RunLifecycle: String, Codable, CaseIterable, Sendable {
    case observed
    case running
    case stalled
    case completed
    case failed
    case interrupted

    public var displayName: String {
        switch self {
        case .observed: "Observed"
        case .running: "Running"
        case .stalled: "Stalled"
        case .completed: "Completed"
        case .failed: "Failed"
        case .interrupted: "Interrupted"
        }
    }
}

public struct MetricPoint: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let step: Double?
    public let value: Double

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        step: Double?,
        value: Double
    ) {
        self.id = id
        self.timestamp = timestamp
        self.step = step
        self.value = value
    }
}

public struct TrainingRunSnapshot: Identifiable, Codable, Hashable, Sendable {
    public var id: String { runID }

    /// Stable for an SDK-owned run. A process-only placeholder may be renamed
    /// once the SDK supplies its canonical `run_id`.
    public var runID: String
    public var pid: Int32
    public var parentPID: Int32?
    public var childPIDs: [Int32]
    public var name: String
    public var script: String?
    public var command: String
    public var workingDirectory: String?
    public var logDirectory: String?
    public var lifecycle: RunLifecycle
    public var evidence: RunEvidence
    public var current: Double?
    public var total: Double?
    public var unit: String
    public var speedPerSecond: Double?
    /// Raw per-process `%CPU` from macOS `ps`.  This is a multi-core value,
    /// so a process using two full cores is reported near 200 rather than
    /// being forced into a 0...100 whole-machine percentage.
    public var cpuPercent: Double?
    public var memoryPercent: Double?
    /// GPU utilisation as a percentage when exposed by an SDK/TensorBoard
    /// metric.  Optional keeps older persisted snapshots source-compatible.
    public var gpuPercent: Double?
    public var startedAt: Date?
    public var updatedAt: Date
    public var metrics: [String: Double]
    public var metricAliases: [String: String]
    public var message: String?

    public init(
        runID: String,
        pid: Int32,
        parentPID: Int32? = nil,
        childPIDs: [Int32] = [],
        name: String,
        script: String? = nil,
        command: String,
        workingDirectory: String? = nil,
        logDirectory: String? = nil,
        lifecycle: RunLifecycle = .observed,
        evidence: RunEvidence = .process,
        current: Double? = nil,
        total: Double? = nil,
        unit: String = "step",
        speedPerSecond: Double? = nil,
        cpuPercent: Double? = nil,
        memoryPercent: Double? = nil,
        gpuPercent: Double? = nil,
        startedAt: Date? = nil,
        updatedAt: Date = Date(),
        metrics: [String: Double] = [:],
        metricAliases: [String: String] = [:],
        message: String? = nil
    ) {
        self.runID = runID
        self.pid = pid
        self.parentPID = parentPID
        self.childPIDs = childPIDs
        self.name = name
        self.script = script
        self.command = command
        self.workingDirectory = workingDirectory
        self.logDirectory = logDirectory
        self.lifecycle = lifecycle
        self.evidence = evidence
        self.current = current
        self.total = total
        self.unit = unit
        self.speedPerSecond = speedPerSecond
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.gpuPercent = gpuPercent
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.metrics = metrics
        self.metricAliases = metricAliases
        self.message = message
    }

    public var progressFraction: Double? {
        guard let current, let total, total > 0 else { return nil }
        return min(max(current / total, 0), 1)
    }

    /// Equivalent occupied CPU cores derived from the raw process `%CPU`.
    /// For example, 275 `%CPU` corresponds to approximately 2.75 cores.
    public var cpuCores: Double? {
        guard let cpuPercent, cpuPercent.isFinite else { return nil }
        return max(cpuPercent, 0) / 100
    }

    public var estimatedRemainingSeconds: TimeInterval? {
        guard let current, let total, let speedPerSecond, speedPerSecond > 0 else {
            return nil
        }
        return max(total - current, 0) / speedPerSecond
    }

    /// The terminal timestamp for a finished run. Active runs do not have an
    /// end timestamp until a terminal SDK/process event is observed.
    public var endedAt: Date? {
        switch lifecycle {
        case .completed, .failed, .interrupted:
            updatedAt
        case .observed, .running, .stalled:
            nil
        }
    }

    /// Elapsed wall-clock time from `startedAt` to the terminal timestamp, or
    /// to `now` while the run is active. Missing starts have no duration.
    public func duration(at now: Date = Date()) -> TimeInterval? {
        guard let startedAt else { return nil }
        let end = endedAt ?? now
        return max(end.timeIntervalSince(startedAt), 0)
    }
}

public struct MonitorEvent: Codable, Sendable {
    public var version: Int
    public var type: String
    public var runID: String?
    public var pid: Int32
    public var parentPID: Int32?
    public var name: String?
    public var step: Double?
    public var total: Double?
    public var unit: String?
    public var speedPerSecond: Double?
    public var metrics: [String: Double]?
    public var status: String?
    public var message: String?
    public var timestamp: TimeInterval

    enum CodingKeys: String, CodingKey {
        case version
        case type
        case runID = "run_id"
        case pid
        case parentPID = "parent_pid"
        case name
        case step
        case total
        case unit
        case speedPerSecond = "speed_per_second"
        case metrics
        case status
        case message
        case timestamp
    }
}
