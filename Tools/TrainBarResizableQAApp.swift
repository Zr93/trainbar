import SwiftUI
import TrainBarCore

/// Manual QA host for the menu's AppKit resize bridge. Unlike the visual
/// preview, this window intentionally does not use `.windowResizability(.contentSize)`.
@main
struct TrainBarResizableQAApplication: App {
    var body: some Scene {
        WindowGroup("TrainBar Resize QA") {
            MenuPopoverView(
                primaryRuns: Self.runs,
                theme: TrainBarTheme(configValue: "light", glassOpacity: 0.72),
                appearance: AppearanceConfig(language: "zh-Hans", theme: "light")
            )
        }
    }

    private static let runs = (1...8).map { index in
        TrainingRunSnapshot(
            runID: "resize-qa-\(index)",
            pid: Int32(10_000 + index),
            name: "PPO training · seed \(index)",
            script: "train.py",
            command: "python train.py --seed \(index)",
            lifecycle: .running,
            evidence: .inferred,
            current: Double(index) * 100,
            total: 1_000,
            speedPerSecond: 10,
            cpuPercent: 180,
            memoryPercent: 4,
            startedAt: Date().addingTimeInterval(-3_600),
            metrics: ["loss": 0.01 * Double(index), "sps": 10]
        )
    }
}
