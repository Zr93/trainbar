import AppKit
import Combine
import Darwin
import Foundation
import TrainBarCore

@MainActor
final class RunStore: ObservableObject {
    @Published private(set) var runs: [TrainingRunSnapshot] = []
    @Published private(set) var archivedRuns: [TrainingRunSnapshot] = []
    @Published private(set) var histories: [String: [String: [MetricPoint]]] = [:]
    @Published private(set) var config: TrainBarConfig
    @Published private(set) var lastError: String?
    /// Latest lightweight whole-machine resource sample.  Per-run
    /// `TrainingRunSnapshot.cpuPercent` remains the raw multi-core process
    /// value; this separate snapshot is the normalised 0...100 host value.
    @Published private(set) var systemResources: SystemResourceSnapshot?

    private let configStore: ConfigFileStore
    private let archiveStore: ArchiveStore
    private let scanner = ProcessScanner()
    private let resourceScanner = SystemResourceScanner()
    private let tensorBoardReader = TensorBoardEventReader()
    private var socketServer: UnixDatagramServer?
    private var scanTask: Task<Void, Never>?
    private var snapshotsByID: [String: TrainingRunSnapshot] = [:]
    private var runIDByPID: [Int32: String] = [:]
    private var archiveByID: [String: ArchivedRunRecord] = [:]

    init(
        configStore: ConfigFileStore = ConfigFileStore(),
        archiveStore: ArchiveStore = ArchiveStore()
    ) {
        self.configStore = configStore
        self.archiveStore = archiveStore
        do {
            config = try configStore.loadOrCreate()
        } catch {
            config = .default
            lastError = "Config could not be loaded: \(error.localizedDescription)"
        }
        loadArchive()
        startSocket()
        startScanning()
    }

    deinit {
        scanTask?.cancel()
        socketServer?.stop()
    }

    var activeRunCount: Int {
        runs.filter { [.running, .observed, .stalled].contains($0.lifecycle) }.count
    }

    var menuBarProgress: Double? {
        let active = runs.filter { [.running, .observed].contains($0.lifecycle) }
        let fractions = active.compactMap(\.progressFraction)
        guard !fractions.isEmpty else { return nil }
        return fractions.reduce(0, +) / Double(fractions.count)
    }

    /// Runs shown in the primary UI group: SDK/TensorBoard-backed runs are
    /// primary automatically, while process-only runs enter only after an
    /// explicit pin.  `primaryRunOrder` is a UI preference and therefore does
    /// not affect socket/scanner lifecycle.
    var primaryRuns: [TrainingRunSnapshot] {
        let pinned = Set(config.appearance.pinnedObservedRunIDs)
        let candidates = runs.filter { $0.evidence != .process || pinned.contains($0.runID) }
        return orderedPrimaryRuns(candidates)
    }

    /// Process-only runs which have not been promoted into the primary group.
    var observedRuns: [TrainingRunSnapshot] {
        let pinned = Set(config.appearance.pinnedObservedRunIDs)
        return runs.filter { $0.evidence == .process && !pinned.contains($0.runID) }
    }

    /// Promote a process-only run to the primary group and persist only the
    /// appearance ordering fields.  Re-saving these UI preferences must not
    /// restart the monitor socket or process scanner.
    @discardableResult
    func pinToPrimary(_ run: TrainingRunSnapshot) -> Bool {
        guard run.evidence == .process,
              runs.contains(where: { $0.runID == run.runID })
        else { return false }
        var updated = config
        if !updated.appearance.pinnedObservedRunIDs.contains(run.runID) {
            updated.appearance.pinnedObservedRunIDs.append(run.runID)
        }
        if !updated.appearance.primaryRunOrder.contains(run.runID) {
            updated.appearance.primaryRunOrder.append(run.runID)
        }
        return savePresentationConfig(updated)
    }

    @discardableResult
    func pinToPrimary(_ runID: String) -> Bool {
        guard let run = run(id: runID) else { return false }
        return pinToPrimary(run)
    }

    /// Remove a process-only run from the primary group and its saved order.
    @discardableResult
    func unpinFromPrimary(_ run: TrainingRunSnapshot) -> Bool {
        let id = run.runID
        var updated = config
        updated.appearance.pinnedObservedRunIDs.removeAll { $0 == id }
        updated.appearance.primaryRunOrder.removeAll { $0 == id }
        guard updated.appearance != config.appearance else { return true }
        return savePresentationConfig(updated)
    }

    @discardableResult
    func unpinFromPrimary(_ runID: String) -> Bool {
        guard let run = run(id: runID) else {
            var updated = config
            updated.appearance.pinnedObservedRunIDs.removeAll { $0 == runID }
            updated.appearance.primaryRunOrder.removeAll { $0 == runID }
            guard updated.appearance != config.appearance else { return true }
            return savePresentationConfig(updated)
        }
        return unpinFromPrimary(run)
    }

    /// Swap two currently visible primary runs and persist the resulting order
    /// without restarting listeners or scanning.
    @discardableResult
    func swapPrimaryRun(sourceID: String, targetID: String) -> Bool {
        guard sourceID != targetID else { return false }
        let visibleIDs = primaryRuns.map(\.runID)
        guard visibleIDs.contains(sourceID), visibleIDs.contains(targetID) else { return false }

        var order = uniqueIDs(config.appearance.primaryRunOrder.filter { visibleIDs.contains($0) })
        order.append(contentsOf: visibleIDs.filter { !order.contains($0) })
        guard let sourceIndex = order.firstIndex(of: sourceID),
              let targetIndex = order.firstIndex(of: targetID)
        else { return false }
        order.swapAt(sourceIndex, targetIndex)

        var updated = config
        updated.appearance.primaryRunOrder = order
        return savePresentationConfig(updated)
    }

    func run(id: String) -> TrainingRunSnapshot? {
        snapshotsByID[id] ?? archiveByID[id]?.snapshot
    }

    func history(runID: String) -> [String: [MetricPoint]] {
        histories[runID] ?? archiveByID[runID]?.history ?? [:]
    }

    /// Remove every archived run and its durable representation.
    func clearArchive() {
        archiveByID.removeAll(keepingCapacity: false)
        publishArchivedRuns()
        do {
            try archiveStore.clear()
            lastError = nil
        } catch {
            lastError = "Archive could not be cleared: \(error.localizedDescription)"
        }
    }

    /// Remove one archived run and its retained metric history.
    ///
    /// A missing ID is deliberately a no-op: no published state, config, or
    /// error is changed. Persistence is attempted before publishing the
    /// in-memory deletion, so a failed write leaves the record visible.
    @discardableResult
    func removeArchivedRun(id: String) -> Bool {
        guard archiveByID[id] != nil else { return false }
        var remaining = archiveByID
        remaining.removeValue(forKey: id)
        do {
            try archiveStore.save(Array(remaining.values))
        } catch {
            lastError = "Archive could not be saved: \(error.localizedDescription)"
            return false
        }
        archiveByID = remaining
        histories.removeValue(forKey: id)
        publishArchivedRuns()
        lastError = nil
        return true
    }

    func reloadConfig() {
        do {
            config = try configStore.loadOrCreate()
            lastError = nil
            loadArchive()
            startSocket()
            startScanning()
        } catch {
            lastError = "Config could not be reloaded: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func updateConfig(_ updated: TrainBarConfig) -> Bool {
        do {
            try configStore.save(updated)
            config = updated
            lastError = nil
            startSocket()
            startScanning()
            persistArchiveIfEnabled()
            return true
        } catch {
            lastError = "Config could not be saved: \(error.localizedDescription)"
            return false
        }
    }

    func revealConfig() {
        NSWorkspace.shared.activateFileViewerSelecting([configStore.url])
    }

    /// Request a cooperative interrupt from the root Python process for a run.
    /// A PID guard prevents accidentally signalling TrainBar itself or a
    /// process-group sentinel.  The process-exit/SDK event remains the source
    /// of truth for archiving the final interrupted snapshot.
    @discardableResult
    func interrupt(_ run: TrainingRunSnapshot) -> Bool {
        let pid = run.pid
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard pid > 1, pid != ownPID else {
            lastError = "Refused to interrupt unsafe PID \(pid)"
            return false
        }
        guard Darwin.kill(pid, SIGINT) == 0 else {
            let message = String(cString: strerror(errno))
            lastError = "Could not interrupt PID \(pid): \(message)"
            return false
        }

        if var active = snapshotsByID[run.runID] {
            active.message = "Interrupt requested"
            active.updatedAt = Date()
            snapshotsByID[run.runID] = active
            publish()
        }
        lastError = nil
        return true
    }

    /// Reveal a run's script in Finder.  Relative script paths are resolved
    /// against the run's working directory; if no file is present, Finder is
    /// opened at that directory instead.
    func revealScript(_ run: TrainingRunSnapshot) {
        let workingDirectory = run.workingDirectory.map(ConfigFileStore.expandTilde)
        if let rawScript = run.script?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawScript.isEmpty {
            let expanded = ConfigFileStore.expandTilde(rawScript)
            let scriptURL: URL
            if expanded.hasPrefix("/") {
                scriptURL = URL(fileURLWithPath: expanded).standardizedFileURL
            } else if let workingDirectory {
                scriptURL = URL(fileURLWithPath: workingDirectory, isDirectory: true)
                    .appendingPathComponent(expanded)
                    .standardizedFileURL
            } else {
                scriptURL = URL(fileURLWithPath: expanded).standardizedFileURL
            }
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: scriptURL.path, isDirectory: &isDirectory),
               !isDirectory.boolValue {
                NSWorkspace.shared.activateFileViewerSelecting([scriptURL])
                return
            }
        }

        if let workingDirectory {
            NSWorkspace.shared.open(URL(fileURLWithPath: workingDirectory, isDirectory: true))
        } else {
            NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
        }
    }

    private func startSocket() {
        socketServer?.stop()
        let path = ConfigFileStore.expandTilde(config.monitoring.socketPath)
        let server = UnixDatagramServer(path: path)
        server.onMessage = { [weak self] data in
            Task { @MainActor in self?.handleMonitorData(data) }
        }
        do {
            try server.start()
            socketServer = server
        } catch {
            socketServer = nil
            lastError = "SDK receiver could not start: \(error.localizedDescription)"
        }
    }

    private func startScanning() {
        scanTask?.cancel()
        guard config.discovery.enabled else { return }
        scanTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.performScan()
                let interval = max(self?.config.discovery.scanIntervalSeconds ?? 4, 1)
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    private func performScan() async {
        let currentConfig = config
        let scanner = scanner
        let resourceScanner = resourceScanner
        let tensorBoardReader = tensorBoardReader
        do {
            let result = try await Task.detached(priority: .utility) {
                let processes = try scanner.scan(config: currentConfig)
                let systemResources = currentConfig.monitoring.systemResourcesEnabled
                    ? resourceScanner.scan()
                    : nil
                var tensorBoard: [Int32: [TensorBoardScalarEvent]] = [:]
                if currentConfig.monitoring.tensorBoardEnabled {
                    for process in processes {
                        guard let directory = process.logDirectory,
                              FileManager.default.fileExists(atPath: directory)
                        else { continue }
                        let events = tensorBoardReader.readNewScalars(logDirectory: directory)
                        if !events.isEmpty { tensorBoard[process.pid] = events }
                    }
                }
                return (processes, tensorBoard, systemResources)
            }.value
            applyProcessScan(result.0)
            for (pid, events) in result.1 { applyTensorBoardEvents(events, pid: pid) }
            systemResources = result.2
            refreshStaleStates()
            publish()
        } catch {
            lastError = "Process discovery failed: \(error.localizedDescription)"
        }
    }

    private func applyProcessScan(_ processes: [TrainingRunSnapshot]) {
        var livePIDs: Set<Int32> = []
        for process in processes {
            livePIDs.insert(process.pid)
            livePIDs.formUnion(process.childPIDs)
            if let exactID = runIDByPID[process.pid], var existing = snapshotsByID[exactID] {
                existing.parentPID = process.parentPID
                existing.childPIDs = process.childPIDs
                existing.cpuPercent = process.cpuPercent
                existing.memoryPercent = process.memoryPercent
                existing.command = process.command
                existing.script = process.script ?? existing.script
                existing.workingDirectory = process.workingDirectory
                existing.logDirectory = process.logDirectory ?? existing.logDirectory
                existing.metricAliases = process.metricAliases
                existing.startedAt = existing.startedAt ?? process.startedAt
                if existing.total == nil {
                    existing.total = process.total
                    existing.unit = process.unit
                }
                if existing.lifecycle == .interrupted { existing.lifecycle = .running }
                snapshotsByID[exactID] = existing
            } else {
                // A terminal SDK event may beat the process reaper by one
                // scan.  Avoid briefly recreating a process-only active card
                // for that same PID; a genuinely reused PID has a newer
                // process start time and is admitted normally.
                if isProcessAlreadyArchived(process) { continue }
                snapshotsByID[process.runID] = process
                runIDByPID[process.pid] = process.runID
                for childPID in process.childPIDs { runIDByPID[childPID] = process.runID }
            }
        }

        for (id, snapshot) in Array(snapshotsByID) {
            guard !livePIDs.contains(snapshot.pid) else { continue }
            if snapshot.evidence == .process {
                // Process discovery has no reliable exit-code channel.  Keep
                // the snapshot as an interrupted historical record instead
                // of silently dropping a zero-instrumentation run.
                var interrupted = snapshot
                interrupted.lifecycle = .interrupted
                interrupted.message = "Process ended; exit status unknown"
                interrupted.updatedAt = Date()
                snapshotsByID[id] = interrupted
                archiveRun(id: id, persist: false)
            } else if [.running, .observed, .stalled].contains(snapshot.lifecycle) {
                var interrupted = snapshot
                interrupted.lifecycle = .interrupted
                interrupted.message = "Process exited without a completion event"
                interrupted.updatedAt = Date()
                snapshotsByID[id] = interrupted
                archiveRun(id: id, persist: false)
            } else if isTerminal(snapshot.lifecycle) {
                // A terminal snapshot should never stay in the active map,
                // even if it was produced by an earlier scan before publish.
                archiveRun(id: id, persist: false)
            }
        }
        persistArchiveIfEnabled()
    }

    private func applyTensorBoardEvents(
        _ events: [TensorBoardScalarEvent],
        pid: Int32
    ) {
        guard let runID = runIDByPID[pid], var run = snapshotsByID[runID] else { return }
        if run.evidence != .exact { run.evidence = .inferred }
        run.lifecycle = .running
        if let latest = events.max(by: { $0.step < $1.step }) {
            run.current = Double(latest.step)
            run.updatedAt = latest.timestamp
        }
        var runHistory = histories[runID, default: [:]]
        for event in events {
            let metric = metricName(for: event.tag, aliases: run.metricAliases)
            run.metrics[metric] = event.value
            if let gpu = gpuPercent(metric: metric, value: event.value)
                ?? gpuPercent(metric: event.tag, value: event.value) {
                run.gpuPercent = gpu
            }
            if metric.lowercased().hasSuffix("/sps") || metric.lowercased() == "sps" {
                run.speedPerSecond = event.value
            }
            appendHistory(
                &runHistory,
                metric: metric,
                point: MetricPoint(
                    timestamp: event.timestamp,
                    step: Double(event.step),
                    value: event.value
                )
            )
        }
        histories[runID] = runHistory
        snapshotsByID[runID] = run
    }

    private func metricName(for tag: String, aliases: [String: String]) -> String {
        if let exact = aliases[tag] { return exact }
        if let match = aliases.first(where: {
            tag.caseInsensitiveCompare($0.key) == .orderedSame
                || tag.lowercased().hasSuffix("/\($0.key.lowercased())")
        }) {
            return match.value
        }
        return tag
    }

    private func handleMonitorData(_ data: Data) {
        guard let event = try? JSONDecoder().decode(MonitorEvent.self, from: data) else {
            lastError = "Ignored an invalid SDK event"
            return
        }
        let runID = event.runID?.isEmpty == false ? event.runID! : "sdk-\(event.pid)"
        let eventLifecycle = lifecycle(event: event)

        // A process can disappear before its final SDK datagram arrives.  Do
        // not resurrect a run that is already archived for a non-terminal
        // heartbeat; merge a late terminal event into the existing record.
        if snapshotsByID[runID] == nil, let archived = archiveByID[runID] {
            guard isTerminal(eventLifecycle) else { return }
            var run = archived.snapshot
            var history = archived.history
            apply(event: event, to: &run, history: &history)
            archiveByID[runID] = ArchivedRunRecord(
                snapshot: run,
                history: history,
                archivedAt: archived.archivedAt
            )
            publishArchivedRuns()
            persistArchiveIfEnabled()
            return
        }

        let previousID = runIDByPID[event.pid]
        var run = previousID.flatMap { snapshotsByID[$0] }
            ?? snapshotsByID[runID]
            ?? TrainingRunSnapshot(
                runID: runID,
                pid: event.pid,
                parentPID: event.parentPID,
                name: event.name ?? "Python \(event.pid)",
                command: "python",
                lifecycle: .running,
                evidence: .exact
            )

        if let previousID, previousID != runID {
            snapshotsByID.removeValue(forKey: previousID)
            run.runID = runID
            migratePresentationID(from: previousID, to: runID)
            if let oldHistory = histories.removeValue(forKey: previousID) {
                histories[runID] = oldHistory
            }
            let associatedPIDs = runIDByPID.compactMap { pid, mappedID in
                mappedID == previousID ? pid : nil
            }
            for pid in associatedPIDs { runIDByPID[pid] = runID }
        }
        var eventHistory = histories[runID, default: [:]]
        apply(event: event, to: &run, history: &eventHistory)
        histories[runID] = eventHistory
        snapshotsByID[runID] = run
        if isTerminal(run.lifecycle) {
            archiveRun(id: runID)
        } else {
            runIDByPID[event.pid] = runID
            lastError = nil
            publish()
        }
    }

    private func apply(
        event: MonitorEvent,
        to run: inout TrainingRunSnapshot,
        history: inout [String: [MetricPoint]]
    ) {
        run.evidence = .exact
        run.name = event.name ?? run.name
        run.parentPID = event.parentPID ?? run.parentPID
        run.current = event.step ?? run.current
        run.total = event.total ?? run.total
        run.unit = event.unit ?? run.unit
        run.speedPerSecond = event.speedPerSecond ?? run.speedPerSecond
        run.message = event.message ?? run.message
        run.updatedAt = event.timestamp > 0
            ? Date(timeIntervalSince1970: event.timestamp)
            : Date()
        if run.startedAt == nil,
           event.type.lowercased() == "start",
           event.timestamp > 0 {
            run.startedAt = Date(timeIntervalSince1970: event.timestamp)
        }
        run.lifecycle = lifecycle(event: event)

        for (metric, value) in event.metrics ?? [:] where value.isFinite {
            run.metrics[metric] = value
            if let gpu = gpuPercent(metric: metric, value: value) {
                run.gpuPercent = gpu
            }
            appendHistory(
                &history,
                metric: metric,
                point: MetricPoint(timestamp: run.updatedAt, step: run.current, value: value)
            )
        }
    }

    private func gpuPercent(metric: String, value: Double) -> Double? {
        let canonical = metric
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: "/", with: "_")
        let names = ["gpu", "gpu_percent", "gpu_utilization"]
        guard names.contains(where: {
            canonical == $0 || canonical.hasSuffix("_\($0)")
        }) else { return nil }
        return value.isFinite ? value : nil
    }

    private func lifecycle(event: MonitorEvent) -> RunLifecycle {
        let status = (event.status ?? event.type).lowercased()
        switch status {
        case "complete", "completed", "success", "finished", "finish": return .completed
        case "failed", "error": return .failed
        case "interrupted", "cancelled", "canceled": return .interrupted
        default: return .running
        }
    }

    private func appendHistory(
        _ runHistory: inout [String: [MetricPoint]],
        metric: String,
        point: MetricPoint
    ) {
        var series = runHistory[metric, default: []]
        if let last = series.last,
           last.step == point.step,
           last.value == point.value {
            return
        }
        series.append(point)
        let limit = max(config.monitoring.historyPointLimit, 10)
        if series.count > limit { series.removeFirst(series.count - limit) }
        runHistory[metric] = series
    }

    private func orderedPrimaryRuns(_ candidates: [TrainingRunSnapshot]) -> [TrainingRunSnapshot] {
        var orderIndex: [String: Int] = [:]
        for (index, id) in config.appearance.primaryRunOrder.enumerated()
            where orderIndex[id] == nil {
            orderIndex[id] = index
        }
        return candidates.enumerated().sorted { left, right in
            let leftRank = orderIndex[left.element.runID] ?? Int.max
            let rightRank = orderIndex[right.element.runID] ?? Int.max
            if leftRank != rightRank { return leftRank < rightRank }
            return left.offset < right.offset
        }.map(\.element)
    }

    private func uniqueIDs(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        return ids.filter { seen.insert($0).inserted }
    }

    @discardableResult
    private func savePresentationConfig(_ updated: TrainBarConfig) -> Bool {
        guard updated.appearance != config.appearance else { return true }
        do {
            try configStore.save(updated)
            config = updated
            lastError = nil
            return true
        } catch {
            lastError = "Config could not be saved: \(error.localizedDescription)"
            return false
        }
    }

    private func cleanupRunPresentation(for runID: String) {
        var updated = config
        updated.appearance.pinnedObservedRunIDs.removeAll { $0 == runID }
        updated.appearance.primaryRunOrder.removeAll { $0 == runID }
        _ = savePresentationConfig(updated)
    }

    /// Move a process placeholder's presentation identity to the canonical
    /// SDK run ID. Exact runs are primary by evidence, so the observed pin is
    /// no longer needed; the explicit order entry is retained under the new
    /// ID to avoid a visible jump when the SDK event arrives.
    private func migratePresentationID(from oldID: String, to newID: String) {
        guard oldID != newID else { return }
        var updated = config
        let mappedOrder = uniqueIDs(updated.appearance.primaryRunOrder.map {
            $0 == oldID ? newID : $0
        })
        let mappedPins = uniqueIDs(updated.appearance.pinnedObservedRunIDs.map {
            $0 == oldID ? newID : $0
        }).filter { $0 != newID }
        guard mappedOrder != updated.appearance.primaryRunOrder
                || mappedPins != updated.appearance.pinnedObservedRunIDs
        else { return }
        updated.appearance.primaryRunOrder = mappedOrder
        updated.appearance.pinnedObservedRunIDs = mappedPins
        _ = savePresentationConfig(updated)
    }

    private func loadArchive() {
        do {
            let records = try archiveStore.load()
            archiveByID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
            publishArchivedRuns()
        } catch {
            archiveByID = [:]
            publishArchivedRuns()
            lastError = "Archive could not be loaded: \(error.localizedDescription)"
        }
    }

    private func archiveRun(id: String, persist: Bool = true) {
        guard config.monitoring.keepCompletedRuns else {
            removeActiveRun(id: id)
            return
        }
        guard let snapshot = snapshotsByID.removeValue(forKey: id) else { return }
        let history = histories.removeValue(forKey: id) ?? [:]
        removePIDMappings(for: id)
        archiveByID[id] = ArchivedRunRecord(
            snapshot: snapshot,
            history: history,
            archivedAt: Date()
        )
        cleanupRunPresentation(for: id)
        trimArchive()
        publish()
        publishArchivedRuns()
        if persist { persistArchiveIfEnabled() }
    }

    private func removeActiveRun(id: String) {
        snapshotsByID.removeValue(forKey: id)
        histories.removeValue(forKey: id)
        removePIDMappings(for: id)
        cleanupRunPresentation(for: id)
        publish()
    }

    private func removePIDMappings(for runID: String) {
        let pids = runIDByPID.compactMap { pid, mappedID in
            mappedID == runID ? pid : nil
        }
        for pid in pids { runIDByPID.removeValue(forKey: pid) }
    }

    private func trimArchive() {
        let records = archiveByID.values
            .sorted { left, right in
                if left.archivedAt != right.archivedAt {
                    return left.archivedAt > right.archivedAt
                }
                return left.id < right.id
            }
            .prefix(ArchiveStore.maxRecords)
        archiveByID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
    }

    private func persistArchiveIfEnabled() {
        guard config.monitoring.keepCompletedRuns else { return }
        do {
            try archiveStore.save(Array(archiveByID.values))
        } catch {
            lastError = "Archive could not be saved: \(error.localizedDescription)"
        }
    }

    private func publishArchivedRuns() {
        archivedRuns = archiveByID.values
            .sorted { left, right in
                if left.archivedAt != right.archivedAt {
                    return left.archivedAt > right.archivedAt
                }
                return left.id < right.id
            }
            .map(\.snapshot)
    }

    private func isTerminal(_ lifecycle: RunLifecycle) -> Bool {
        [.completed, .failed, .interrupted].contains(lifecycle)
    }

    private func isProcessAlreadyArchived(_ process: TrainingRunSnapshot) -> Bool {
        archiveByID.values.contains { record in
            guard record.snapshot.pid == process.pid else { return false }
            guard let startedAt = process.startedAt else { return true }
            return record.archivedAt >= startedAt
        }
    }

    private func refreshStaleStates() {
        let staleAfter = max(config.monitoring.staleAfterSeconds, 5)
        for (id, snapshot) in Array(snapshotsByID) where snapshot.evidence != .process {
            guard [.running, .stalled].contains(snapshot.lifecycle) else { continue }
            var updated = snapshot
            updated.lifecycle = Date().timeIntervalSince(snapshot.updatedAt) > staleAfter
                ? .stalled
                : .running
            snapshotsByID[id] = updated
        }
    }

    private func publish() {
        let order: [RunLifecycle: Int] = [
            .running: 0, .stalled: 1, .observed: 2,
            .failed: 3, .interrupted: 4, .completed: 5,
        ]
        runs = snapshotsByID.values.filter { !isTerminal($0.lifecycle) }.sorted { left, right in
            let leftRank = order[left.lifecycle, default: 9]
            let rightRank = order[right.lifecycle, default: 9]
            if leftRank != rightRank { return leftRank < rightRank }
            return left.updatedAt > right.updatedAt
        }
    }
}
