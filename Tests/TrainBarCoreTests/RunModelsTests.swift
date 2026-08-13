import Testing
@testable import TrainBarCore

@Test func progressIsClamped() {
    let run = TrainingRunSnapshot(
        runID: "sample",
        pid: 42,
        name: "sample",
        command: "python train.py",
        current: 120,
        total: 100
    )
    #expect(run.progressFraction == 1)
}

@Test func etaUsesCurrentSpeed() {
    let run = TrainingRunSnapshot(
        runID: "sample",
        pid: 42,
        name: "sample",
        command: "python train.py",
        current: 40,
        total: 100,
        speedPerSecond: 2
    )
    #expect(run.estimatedRemainingSeconds == 30)
}

@Test func processGroupingKeepsSiblingTrainingRunsAndHidesWorkers() {
    let coordinator = TrainingRunSnapshot(
        runID: "process-100",
        pid: 100,
        name: "sweep",
        command: "python run_sweep.py --max-parallel 2",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 1,
        memoryPercent: 1
    )
    let first = TrainingRunSnapshot(
        runID: "process-101",
        pid: 101,
        parentPID: 100,
        name: "train",
        command: "python train.py --seed 0",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 5,
        memoryPercent: 2
    )
    let second = TrainingRunSnapshot(
        runID: "process-102",
        pid: 102,
        parentPID: 100,
        name: "train",
        command: "python train.py --seed 1",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 6,
        memoryPercent: 3
    )
    let firstWorker = TrainingRunSnapshot(
        runID: "process-201",
        pid: 201,
        parentPID: 101,
        name: "Python 201",
        command: "python -c from multiprocessing.spawn import spawn_main --multiprocessing-fork",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 40,
        memoryPercent: 4
    )
    let tracker = TrainingRunSnapshot(
        runID: "process-202",
        pid: 202,
        parentPID: 102,
        name: "Python 202",
        command: "python -c from multiprocessing.resource_tracker import main",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 0,
        memoryPercent: 0.1
    )
    let directDeepSpeedTraining = TrainingRunSnapshot(
        runID: "process-103",
        pid: 103,
        name: "train",
        command: "python train.py --deepspeed configs/ds.json",
        lifecycle: .observed,
        evidence: .process,
        cpuPercent: 7,
        memoryPercent: 2
    )

    let grouped = ProcessScanner.groupProcesses([
        coordinator, first, second, firstWorker, tracker, directDeepSpeedTraining,
    ])
    #expect(Set(grouped.map(\.pid)) == Set([101, 102, 103]))
    #expect(grouped.first(where: { $0.pid == 101 })?.childPIDs == [201])
    #expect(grouped.first(where: { $0.pid == 101 })?.cpuPercent == 45)
    #expect(grouped.first(where: { $0.pid == 102 })?.childPIDs == [202])
}
