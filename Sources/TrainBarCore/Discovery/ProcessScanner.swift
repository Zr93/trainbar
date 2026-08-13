import Foundation

public final class ProcessScanner: @unchecked Sendable {
    private let lock = NSLock()
    private var cwdCache: [Int32: String] = [:]

    public init() {}

    public func scan(config: TrainBarConfig) throws -> [TrainingRunSnapshot] {
        guard config.discovery.enabled else { return [] }
        let output = try Self.run(
            executable: "/bin/ps",
            arguments: ["-x", "-o", "pid=,ppid=,etime=,%cpu=,%mem=,command="]
        )
        let parsed = output.split(whereSeparator: \.isNewline).compactMap { line in
            parseLine(String(line), config: config)
        }
        if config.discovery.groupChildProcesses {
            return Self.groupProcesses(parsed)
        }
        // multiprocessing helpers are implementation details, not training
        // runs. Keep them hidden even when hierarchy aggregation is disabled.
        return parsed.filter { !Self.isHelperProcess($0.command) }
    }

    private func parseLine(
        _ line: String,
        config: TrainBarConfig
    ) -> TrainingRunSnapshot? {
        let columns = line.split(
            maxSplits: 5,
            omittingEmptySubsequences: true,
            whereSeparator: \.isWhitespace
        )
        guard columns.count == 6,
              let pid = Int32(columns[0]),
              let parentPID = Int32(columns[1])
        else { return nil }

        let command = String(columns[5])
        guard isCandidate(command, config: config.discovery) else { return nil }

        let tokens = Self.commandTokens(command)
        let isHelper = Self.isHelperProcess(command)
        let script = Self.scriptName(tokens: tokens)
        let elapsedSeconds = Self.elapsedSeconds(String(columns[2]))
        let custom = matchingAdapter(command: command, adapters: config.customAdapters)
        let totalInfo = Self.totalInfo(tokens: tokens, customArgument: custom?.totalArgument)
        // Resolving cwd launches lsof. Do it only for user-facing processes;
        // a training job may own dozens of short-lived multiprocessing helpers.
        let workingDirectory = isHelper ? nil : cachedWorkingDirectory(pid: pid)
        let logDirectory = isHelper ? nil : Self.resolveLogDirectory(
            tokens: tokens,
            customArgument: custom?.logDirectoryArgument,
            workingDirectory: workingDirectory,
            script: script
        )
        let baseName = custom?.displayName
            ?? script.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
            ?? "Python \(pid)"
        let displayName = isHelper
            ? baseName
            : Self.enrichedDisplayName(base: baseName, tokens: tokens, logDirectory: logDirectory)

        return TrainingRunSnapshot(
            runID: "process-\(pid)",
            pid: pid,
            parentPID: parentPID,
            name: displayName,
            script: script,
            command: command,
            workingDirectory: workingDirectory,
            logDirectory: logDirectory,
            lifecycle: .observed,
            evidence: .process,
            current: nil,
            total: totalInfo?.value,
            unit: totalInfo?.unit ?? "step",
            cpuPercent: Double(columns[3]),
            memoryPercent: Double(columns[4]),
            startedAt: elapsedSeconds.map { Date().addingTimeInterval(-$0) },
            metricAliases: custom?.metricAliases ?? [:]
        )
    }

    private func isCandidate(_ command: String, config: DiscoveryConfig) -> Bool {
        let lower = command.lowercased()
        if config.ignoreJupyter && (
            lower.contains("ipykernel_launcher")
                || lower.contains("jupyter-lsp")
                || lower.contains("jupyter-notebook")
        ) { return false }
        let builtInExcludes = [
            "pyright", "basedpyright", "language_server", "languageserver",
            "debugpy/launcher"
        ]
        if builtInExcludes.contains(where: lower.contains) { return false }
        if Self.matchesAny(command, patterns: config.excludePatterns) { return false }
        if Self.matchesAny(command, patterns: config.includePatterns) { return true }

        let executableHints = [
            "python", "torchrun", "accelerate launch", "deepspeed", "ray::"
        ]
        return executableHints.contains(where: lower.contains)
    }

    private func matchingAdapter(
        command: String,
        adapters: [CustomAdapterConfig]
    ) -> CustomAdapterConfig? {
        adapters.first { adapter in
            adapter.enabled && Self.matches(command, pattern: adapter.commandPattern)
        }
    }

    private func cachedWorkingDirectory(pid: Int32) -> String? {
        lock.lock()
        if let cached = cwdCache[pid] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let candidates = ["/usr/sbin/lsof", "/usr/bin/lsof"]
        guard let executable = candidates.first(where: FileManager.default.isExecutableFile(atPath:))
        else { return nil }
        guard let output = try? Self.run(
            executable: executable,
            arguments: ["-a", "-p", String(pid), "-d", "cwd", "-Fn"]
        ) else { return nil }
        guard let pathLine = output.split(whereSeparator: \.isNewline)
            .map(String.init)
            .first(where: { $0.hasPrefix("n/") })
        else { return nil }
        let path = String(pathLine.dropFirst())
        lock.lock()
        cwdCache[pid] = path
        lock.unlock()
        return path
    }

    /// Keep each actual training command as a separate run, hide a coordinator
    /// that launches several training commands, and roll only implementation
    /// helpers (multiprocessing spawn/resource trackers) into their nearest
    /// visible training ancestor.
    static func groupProcesses(
        _ processes: [TrainingRunSnapshot]
    ) -> [TrainingRunSnapshot] {
        let byPID = Dictionary(uniqueKeysWithValues: processes.map { ($0.pid, $0) })
        let userProcesses = processes.filter { !Self.isHelperProcess($0.command) }
        let userPIDs = Set(userProcesses.map(\.pid))

        // Count only the nearest user-facing parent. Two or more independent
        // Python children means the parent is an orchestrator, not one run.
        var userChildCount: [Int32: Int] = [:]
        for process in userProcesses {
            if let parent = Self.nearestAncestor(
                of: process,
                in: byPID,
                matching: { userPIDs.contains($0.pid) }
            ) {
                userChildCount[parent.pid, default: 0] += 1
            }
        }

        let coordinatorPIDs = Set(userProcesses.compactMap { process -> Int32? in
            if userChildCount[process.pid, default: 0] >= 2
                || Self.isLauncherProcess(process.command) {
                return process.pid
            }
            return nil
        })
        let displayed = userProcesses.filter { !coordinatorPIDs.contains($0.pid) }
        let displayedPIDs = Set(displayed.map(\.pid))
        var grouped = Dictionary(uniqueKeysWithValues: displayed.map { process in
            var clean = process
            clean.childPIDs = []
            return (clean.pid, clean)
        })

        for helper in processes where Self.isHelperProcess(helper.command) {
            guard let owner = Self.nearestAncestor(
                of: helper,
                in: byPID,
                matching: { displayedPIDs.contains($0.pid) }
            ), var run = grouped[owner.pid] else { continue }
            run.childPIDs.append(helper.pid)
            run.cpuPercent = (run.cpuPercent ?? 0) + (helper.cpuPercent ?? 0)
            run.memoryPercent = (run.memoryPercent ?? 0) + (helper.memoryPercent ?? 0)
            grouped[owner.pid] = run
        }

        return grouped.values.map { process in
            var sorted = process
            sorted.childPIDs.sort()
            return sorted
        }.sorted { left, right in
            if left.cpuPercent != right.cpuPercent {
                return (left.cpuPercent ?? 0) > (right.cpuPercent ?? 0)
            }
            return left.pid < right.pid
        }
    }

    private static func nearestAncestor(
        of process: TrainingRunSnapshot,
        in byPID: [Int32: TrainingRunSnapshot],
        matching predicate: (TrainingRunSnapshot) -> Bool
    ) -> TrainingRunSnapshot? {
        var parent = process.parentPID
        var visited: Set<Int32> = [process.pid]
        while let pid = parent, !visited.contains(pid), let candidate = byPID[pid] {
            if predicate(candidate) { return candidate }
            visited.insert(pid)
            parent = candidate.parentPID
        }
        return nil
    }

    static func isHelperProcess(_ command: String) -> Bool {
        let lower = command.lowercased()
        return lower.contains("multiprocessing.spawn")
            || lower.contains("multiprocessing.resource_tracker")
            || lower.contains("multiprocessing.semaphore_tracker")
            || lower.contains("--multiprocessing-fork")
    }

    private static func isLauncherProcess(_ command: String) -> Bool {
        let lower = command.lowercased()
        let tokens = commandTokens(command)
        let executable = tokens.first.map {
            URL(fileURLWithPath: $0).lastPathComponent.lowercased()
        }
        return executable == "torchrun"
            || executable == "deepspeed"
            || (executable == "accelerate" && tokens.dropFirst().first?.lowercased() == "launch")
            || lower.contains("-m torch.distributed.run")
    }

    private static func enrichedDisplayName(
        base: String,
        tokens: [String],
        logDirectory: String?
    ) -> String {
        var qualifiers: [String] = []
        let seed = argument("--seed", tokens: tokens)
        if let seed { qualifiers.append("seed \(seed)") }

        if let logDirectory {
            let ignored = Set([
                "tensorboard", "logs", "log", "runs", "run",
                seed.map { "seed\($0)" } ?? "",
            ])
            let components = URL(fileURLWithPath: logDirectory).pathComponents
            if let variant = components.reversed().first(where: { component in
                let lower = component.lowercased()
                return !ignored.contains(lower) && lower != "/" && !lower.isEmpty
            }), variant.count <= 28, variant != base {
                qualifiers.append(variant.replacingOccurrences(of: "_", with: "-"))
            }
        }

        guard !qualifiers.isEmpty else { return base }
        return ([base] + qualifiers).joined(separator: " · ")
    }

    private static func totalInfo(
        tokens: [String],
        customArgument: String?
    ) -> (value: Double, unit: String)? {
        let stepFlags = [
            customArgument,
            "--total-timesteps", "--total_timesteps",
            "--total-steps", "--total_steps",
            "--max-steps", "--max_steps", "--steps",
        ].compactMap { $0 }
        for flag in stepFlags {
            if let value = argument(flag, tokens: tokens).flatMap(Double.init) {
                return (value, "step")
            }
        }
        if let epochs = argument("--num-train-epochs", tokens: tokens).flatMap(Double.init)
            ?? argument("--num_train_epochs", tokens: tokens).flatMap(Double.init)
            ?? argument("--epochs", tokens: tokens).flatMap(Double.init) {
            return (epochs, "epoch")
        }
        if let episodes = argument("--total-episodes", tokens: tokens).flatMap(Double.init)
            ?? argument("--total_episodes", tokens: tokens).flatMap(Double.init)
            ?? argument("--episodes", tokens: tokens).flatMap(Double.init) {
            return (episodes, "episode")
        }
        return nil
    }

    private static func resolveLogDirectory(
        tokens: [String],
        customArgument: String?,
        workingDirectory: String?,
        script: String?
    ) -> String? {
        let flags = [
            customArgument,
            "--log-dir", "--log_dir",
            "--logging-dir", "--logging_dir",
            "--tensorboard-log", "--tensorboard_log",
            "--default-root-dir", "--default_root_dir",
        ].compactMap { $0 }
        guard let raw = flags.lazy.compactMap({ argument($0, tokens: tokens) }).first else {
            return nil
        }
        let expanded = ConfigFileStore.expandTilde(raw)
        if expanded.hasPrefix("/") { return expanded }
        if let workingDirectory {
            return URL(fileURLWithPath: workingDirectory, isDirectory: true)
                .appendingPathComponent(expanded).standardized.path
        }
        if let script, script.hasPrefix("/") {
            var ancestor = URL(fileURLWithPath: script).deletingLastPathComponent()
            for _ in 0..<6 {
                let candidate = ancestor.appendingPathComponent(expanded).standardized
                if FileManager.default.fileExists(atPath: candidate.path) {
                    return candidate.path
                }
                ancestor.deleteLastPathComponent()
            }
        }
        return raw
    }

    private static func scriptName(tokens: [String]) -> String? {
        if let index = tokens.firstIndex(of: "-m"), tokens.indices.contains(index + 1) {
            return tokens[index + 1]
        }
        return tokens.first { $0.hasSuffix(".py") }
    }

    private static func argument(_ flag: String, tokens: [String]) -> String? {
        if let token = tokens.first(where: { $0.hasPrefix("\(flag)=") }) {
            return String(token.dropFirst(flag.count + 1))
        }
        guard let index = tokens.firstIndex(of: flag), tokens.indices.contains(index + 1) else {
            return nil
        }
        return tokens[index + 1]
    }

    static func commandTokens(_ command: String) -> [String] {
        var result: [String] = []
        var current = ""
        var quote: Character?
        var escaped = false
        for character in command {
            if escaped {
                current.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if let activeQuote = quote {
                if character == activeQuote { quote = nil } else { current.append(character) }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character.isWhitespace {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    static func elapsedSeconds(_ value: String) -> TimeInterval? {
        let dayParts = value.split(separator: "-", maxSplits: 1).map(String.init)
        let days = dayParts.count == 2 ? Double(dayParts[0]) ?? 0 : 0
        let clock = (dayParts.count == 2 ? dayParts[1] : dayParts[0])
            .split(separator: ":").compactMap { Double($0) }
        guard clock.count == 2 || clock.count == 3 else { return nil }
        let hours = clock.count == 3 ? clock[0] : 0
        let minutes = clock.count == 3 ? clock[1] : clock[0]
        let seconds = clock.count == 3 ? clock[2] : clock[1]
        return days * 86_400 + hours * 3_600 + minutes * 60 + seconds
    }

    private static func matchesAny(_ value: String, patterns: [String]) -> Bool {
        patterns.contains { matches(value, pattern: $0) }
    }

    private static func matches(_ value: String, pattern: String) -> Bool {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        else { return false }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return expression.firstMatch(in: value, range: range) != nil
    }

    private static func run(executable: String, arguments: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.executableRuntimeMismatch)
        }
        return String(decoding: data, as: UTF8.self)
    }
}
