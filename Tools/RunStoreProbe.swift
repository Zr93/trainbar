import Foundation
import TrainBarCore

/// End-to-end probe for the app-facing event path: Python SDK -> Unix
/// datagram -> RunStore -> durable archive. It uses only a temporary config,
/// socket, and archive, so it never touches a user's TrainBar state.
@main
struct RunStoreProbe {
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 3 else {
            throw CocoaError(.fileReadInvalidFileName)
        }

        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let socketPath = root.appendingPathComponent("trainbar.sock").path
        let configStore = ConfigFileStore(url: root.appendingPathComponent("config.json"))
        let archiveStore = ArchiveStore(url: root.appendingPathComponent("archive.json"))

        var config = TrainBarConfig.default
        config.discovery.enabled = true
        config.discovery.scanIntervalSeconds = 1
        config.discovery.groupChildProcesses = false
        config.monitoring.socketPath = socketPath
        try configStore.save(config)

        let store = RunStore(configStore: configStore, archiveStore: archiveStore)

        // Two process-only jobs exercise Observed -> Pin -> primary swap. The
        // commands carry unique marker arguments so assertions ignore any
        // unrelated Python process on the machine.
        let observedA = Process()
        observedA.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        observedA.arguments = ["-c", "import time; time.sleep(15)", "trainbar-order-a"]
        let observedB = Process()
        observedB.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        observedB.arguments = ["-c", "import time; time.sleep(15)", "trainbar-order-b"]
        try observedA.run()
        try observedB.run()
        defer {
            if observedA.isRunning { observedA.terminate() }
            if observedB.isRunning { observedB.terminate() }
        }

        // ProcessScanner also resolves working directories through lsof, so
        // allow more than one scan interval on a busy developer machine.
        try await Task.sleep(for: .milliseconds(4_000))
        let observedPIDs = Set([Int32(observedA.processIdentifier), Int32(observedB.processIdentifier)])
        let observed = store.observedRuns.filter { observedPIDs.contains($0.pid) }
        precondition(observed.count == 2)
        precondition(store.pinToPrimary(observed[0]))
        precondition(store.pinToPrimary(observed[1]))
        let beforeSwap = store.primaryRuns.filter { observedPIDs.contains($0.pid) }.map(\.runID)
        precondition(beforeSwap.count == 2)
        precondition(store.swapPrimaryRun(sourceID: beforeSwap[0], targetID: beforeSwap[1]))
        let afterSwap = store.primaryRuns.filter { observedPIDs.contains($0.pid) }.map(\.runID)
        precondition(afterSwap == Array(beforeSwap.reversed()))
        let persistedOrder = try configStore.loadOrCreate().appearance.primaryRunOrder
        precondition(persistedOrder.firstIndex(of: afterSwap[0])! < persistedOrder.firstIndex(of: afterSwap[1])!)
        precondition(store.unpinFromPrimary(afterSwap[0]))
        precondition(store.unpinFromPrimary(afterSwap[1]))
        precondition(store.observedRuns.filter { observedPIDs.contains($0.pid) }.count == 2)

        let sender = Process()
        sender.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        sender.arguments = [
            "-c",
            "from trainbar import monitor; r=monitor(total=2,name='probe'); r.update(2,gpu_percent=71.5); r.finish()",
        ]
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONPATH"] = CommandLine.arguments[2]
        environment["TRAINBAR_SOCKET"] = socketPath
        sender.environment = environment
        try sender.run()
        sender.waitUntilExit()
        precondition(sender.terminationStatus == 0)

        let secondSender = Process()
        secondSender.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        secondSender.arguments = [
            "-c",
            "from trainbar import monitor; r=monitor(total=3,name='probe-second'); r.update(3,loss=0.125); r.finish()",
        ]
        secondSender.environment = environment
        try secondSender.run()
        secondSender.waitUntilExit()
        precondition(secondSender.terminationStatus == 0)

        try await Task.sleep(for: .milliseconds(500))
        precondition(store.runs.filter { observedPIDs.contains($0.pid) }.count == 2)
        guard let archivedProbe = store.archivedRuns.first(where: { $0.name == "probe" }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        precondition(archivedProbe.lifecycle == .completed)
        precondition(archivedProbe.gpuPercent == 71.5)
        precondition(archivedProbe.startedAt != nil)
        precondition(archivedProbe.endedAt != nil)
        precondition(archivedProbe.duration() != nil)
        let persisted = try archiveStore.load()
        precondition(persisted.contains { $0.snapshot.name == "probe" })
        precondition(persisted.contains { $0.snapshot.name == "probe-second" })

        let removedID = archivedProbe.runID
        let archivedIDsBeforeRemoval = Set(store.archivedRuns.map(\.runID))
        precondition(!store.history(runID: removedID).isEmpty)
        precondition(store.removeArchivedRun(id: removedID))
        precondition(store.run(id: removedID) == nil)
        precondition(store.history(runID: removedID).isEmpty)
        precondition(Set(store.archivedRuns.map(\.runID)) == archivedIDsBeforeRemoval.subtracting([removedID]))
        precondition(store.archivedRuns.contains { $0.name == "probe-second" })
        let afterRemoval = try archiveStore.load()
        precondition(Set(afterRemoval.map(\.id)) == archivedIDsBeforeRemoval.subtracting([removedID]))
        precondition(afterRemoval.contains { $0.snapshot.name == "probe-second" })
        precondition(!store.removeArchivedRun(id: removedID))
        let afterMissingRemoval = try archiveStore.load()
        precondition(Set(afterMissingRemoval.map(\.id)) == archivedIDsBeforeRemoval.subtracting([removedID]))

        store.clearArchive()
        precondition(store.archivedRuns.isEmpty)
        print("runstore-probe passed")
    }
}
