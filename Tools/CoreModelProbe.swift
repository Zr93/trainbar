import Foundation
import TrainBarCore

@main
struct CoreModelProbe {
    static func main() throws {
        let progressRun = TrainingRunSnapshot(
            runID: "progress",
            pid: 42,
            name: "progress",
            command: "python train.py",
            current: 120,
            total: 100
        )
        precondition(progressRun.progressFraction == 1)

        let etaRun = TrainingRunSnapshot(
            runID: "eta",
            pid: 43,
            name: "eta",
            command: "python train.py",
            current: 40,
            total: 100,
            speedPerSecond: 2
        )
        precondition(etaRun.estimatedRemainingSeconds == 30)

        let json = Data("""
        {"version":1,"type":"update","run_id":"probe","pid":43,
         "step":12,"total":100,"speed_per_second":4,"metrics":{"loss":0.25},
         "status":"running","timestamp":1}
        """.utf8)
        let event = try JSONDecoder().decode(MonitorEvent.self, from: json)
        precondition(event.runID == "probe")
        precondition(event.speedPerSecond == 4)
        precondition(event.metrics?["loss"] == 0.25)

        // Old config files must pick up new 0.2 display defaults without a
        // migration step or losing an existing theme.
        let legacyConfig = try JSONDecoder().decode(
            TrainBarConfig.self,
            from: Data(#"{"appearance":{"theme":"light"}}"#.utf8)
        )
        precondition(legacyConfig.appearance.theme == "light")
        precondition(legacyConfig.appearance.language == "system")
        precondition(legacyConfig.appearance.showResourceBar)
        precondition(legacyConfig.appearance.showGPU)
        precondition(legacyConfig.appearance.pinnedObservedRunIDs.isEmpty)
        precondition(legacyConfig.appearance.primaryRunOrder.isEmpty)

        let start = Date(timeIntervalSince1970: 100)
        let end = Date(timeIntervalSince1970: 145)
        let finishedRun = TrainingRunSnapshot(
            runID: "duration-finished",
            pid: 45,
            name: "duration",
            command: "python train.py",
            lifecycle: .completed,
            startedAt: start,
            updatedAt: end
        )
        precondition(finishedRun.endedAt == end)
        precondition(finishedRun.duration(at: Date(timeIntervalSince1970: 999)) == 45)

        let activeRun = TrainingRunSnapshot(
            runID: "duration-active",
            pid: 46,
            name: "duration",
            command: "python train.py",
            lifecycle: .running,
            startedAt: start,
            updatedAt: start
        )
        precondition(activeRun.endedAt == nil)
        precondition(activeRun.duration(at: end) == 45)

        let archivedRun = TrainingRunSnapshot(
            runID: "gpu",
            pid: 44,
            name: "gpu",
            command: "python train.py",
            lifecycle: .completed,
            gpuPercent: 73.5
        )
        let archivedData = try JSONEncoder().encode(archivedRun)
        let roundTrip = try JSONDecoder().decode(TrainingRunSnapshot.self, from: archivedData)
        precondition(roundTrip.gpuPercent == 73.5)
        print("core-model-probe passed")
    }
}
