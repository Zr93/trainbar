import Foundation

@main
struct ProcessGroupingProbe {
    static func main() {
        let coordinator = snapshot(
            pid: 100,
            parentPID: nil,
            command: "python run_sweep.py --max-parallel 2",
            cpu: 1
        )
        let first = snapshot(
            pid: 101,
            parentPID: 100,
            command: "python train.py --seed 0",
            cpu: 5
        )
        let second = snapshot(
            pid: 102,
            parentPID: 100,
            command: "python train.py --seed 1",
            cpu: 6
        )
        let worker = snapshot(
            pid: 201,
            parentPID: 101,
            command: "python -c from multiprocessing.spawn import spawn_main --multiprocessing-fork",
            cpu: 40
        )
        let tracker = snapshot(
            pid: 202,
            parentPID: 102,
            command: "python -c from multiprocessing.resource_tracker import main",
            cpu: 0
        )
        let directDeepSpeedTraining = snapshot(
            pid: 103,
            parentPID: nil,
            command: "python train.py --deepspeed configs/ds.json",
            cpu: 7
        )

        let grouped = ProcessScanner.groupProcesses([
            coordinator, first, second, worker, tracker, directDeepSpeedTraining,
        ])
        precondition(Set(grouped.map(\.pid)) == Set([101, 102, 103]))
        precondition(grouped.first(where: { $0.pid == 101 })?.childPIDs == [201])
        precondition(grouped.first(where: { $0.pid == 101 })?.cpuPercent == 45)
        precondition(grouped.first(where: { $0.pid == 102 })?.childPIDs == [202])
        print("process-grouping-probe passed")
    }

    private static func snapshot(
        pid: Int32,
        parentPID: Int32?,
        command: String,
        cpu: Double
    ) -> TrainingRunSnapshot {
        TrainingRunSnapshot(
            runID: "process-\(pid)",
            pid: pid,
            parentPID: parentPID,
            name: "process \(pid)",
            command: command,
            lifecycle: .observed,
            evidence: .process,
            cpuPercent: cpu,
            memoryPercent: 1
        )
    }
}
