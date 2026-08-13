import AppKit
import SwiftUI
import TrainBarCore

@main
struct TrainBarPreviewApplication: App {
    var body: some Scene {
        WindowGroup("TrainBar") {
            PreviewRoot()
        }
        .windowResizability(.contentSize)
    }
}

private struct PreviewRoot: View {
    @State private var selected: TrainingRunSnapshot?
    @State private var primaryRuns = PreviewOptions.emptyState ? [] : PreviewData.primaryRuns
    @State private var observedRuns = PreviewOptions.emptyState ? [] : PreviewData.observedRuns
    @State private var archivedRuns = PreviewData.archivedRuns

    private var appearance: AppearanceConfig {
        AppearanceConfig(
            language: PreviewOptions.language,
            theme: PreviewOptions.theme,
            accentHex: "#73BDF5",
            glassOpacity: PreviewOptions.glassOpacity
        )
    }

    private var theme: TrainBarTheme {
        TrainBarTheme(
            configValue: appearance.theme,
            accentHex: appearance.accentHex,
            glassOpacity: appearance.glassOpacity
        )
    }

    var body: some View {
        if let selected {
            VStack(spacing: 0) {
                HStack {
                    Button("返回", systemImage: "chevron.left") { self.selected = nil }
                    Spacer()
                }
                .padding(12)
                .background(theme.canvas)
                DetailDashboardView(
                    run: selected,
                    metricHistory: PreviewData.history,
                    theme: theme,
                    appearance: .default
                )
                .frame(width: 760, height: 620)
            }
        } else {
            MenuPopoverView(
                primaryRuns: primaryRuns,
                observedRuns: observedRuns,
                archivedRuns: archivedRuns,
                systemResources: PreviewData.systemResources,
                theme: theme,
                appearance: appearance,
                initialObservedExpanded: PreviewOptions.observedExpanded,
                initialArchiveExpanded: PreviewOptions.archiveExpanded,
                onOpenDetails: { selected = $0 },
                onClearArchive: { archivedRuns.removeAll() },
                onRemoveArchivedRun: { run in
                    archivedRuns.removeAll { $0.runID == run.runID }
                },
                onQuit: { NSApp.terminate(nil) },
                onSwapPrimary: { sourceID, targetID in
                    guard let source = primaryRuns.firstIndex(where: { $0.runID == sourceID }),
                          let target = primaryRuns.firstIndex(where: { $0.runID == targetID })
                    else { return }
                    primaryRuns.swapAt(source, target)
                },
                onPinToPrimary: { run in
                    observedRuns.removeAll { $0.runID == run.runID }
                    primaryRuns.append(run)
                },
                onUnpinFromPrimary: { run in
                    primaryRuns.removeAll { $0.runID == run.runID }
                    observedRuns.append(run)
                }
            )
        }
    }
}

private enum PreviewOptions {
    private static let environment = ProcessInfo.processInfo.environment

    static let theme = environment["TRAINBAR_PREVIEW_THEME"] ?? "graphite"
    static let language = environment["TRAINBAR_PREVIEW_LANGUAGE"] ?? "en"
    static let glassOpacity = Double(environment["TRAINBAR_PREVIEW_GLASS"] ?? "") ?? 1
    static let emptyState = environment["TRAINBAR_PREVIEW_EMPTY"] == "1"
    static let observedExpanded = flag("TRAINBAR_PREVIEW_OBSERVED_EXPANDED", defaultValue: !emptyState)
    static let archiveExpanded = flag("TRAINBAR_PREVIEW_ARCHIVE_EXPANDED", defaultValue: !emptyState)
    static let archiveCount: Int = {
        let requested = Int(environment["TRAINBAR_PREVIEW_ARCHIVES"] ?? "") ?? 1
        return min(max(requested, 0), 24)
    }()

    private static func flag(_ key: String, defaultValue: Bool) -> Bool {
        guard let rawValue = environment[key]?.lowercased() else { return defaultValue }
        return ["1", "true", "yes", "on"].contains(rawValue)
    }
}

private enum PreviewData {
    static let runs: [TrainingRunSnapshot] = [
        TrainingRunSnapshot(
            runID: "preview-exact",
            pid: 64102,
            name: "LLM Training 1",
            script: "train_llm.py",
            command: "python train_llm.py --max-steps 240000 --logging-dir runs/llm-1",
            workingDirectory: "/workspace/language-model",
            lifecycle: .running,
            evidence: .exact,
            current: 163_200,
            total: 240_000,
            unit: "step",
            speedPerSecond: 18.7,
            cpuPercent: 292.6,
            memoryPercent: 11.8,
            gpuPercent: 76.4,
            startedAt: Date().addingTimeInterval(-3_800),
            metrics: ["train_loss": 0.182, "tokens_per_second": 2_840]
        ),
        TrainingRunSnapshot(
            runID: "preview-inferred",
            pid: 64518,
            name: "Network Training",
            script: "train_network.py",
            command: "python train_network.py --epochs 40 --log-dir runs/network",
            lifecycle: .running,
            evidence: .inferred,
            current: 27,
            total: 40,
            unit: "epoch",
            speedPerSecond: 0.12,
            cpuPercent: 185.3,
            memoryPercent: 6.1,
            gpuPercent: 54.2,
            startedAt: Date().addingTimeInterval(-5_400),
            metrics: ["validation_accuracy": 0.914, "loss": 0.267]
        ),
    ]

    static let primaryRuns: [TrainingRunSnapshot] = runs

    static let observedRuns: [TrainingRunSnapshot] = [
        TrainingRunSnapshot(
            runID: "preview-observed",
            pid: 64821,
            name: "Vision Fine-tune",
            script: "finetune_vision.py",
            command: "python finetune_vision.py --workers 4",
            lifecycle: .observed,
            evidence: .process,
            cpuPercent: 4.7,
            memoryPercent: 2.4,
            startedAt: Date().addingTimeInterval(-1_540)
        ),
    ]

    static let archivedRuns: [TrainingRunSnapshot] = {
        let now = Date()
        return (0..<PreviewOptions.archiveCount).map { index in
            let runNumber = index + 3
            let finishedAt = now.addingTimeInterval(-1_800 - Double(index) * 420)
            let startedAt = finishedAt.addingTimeInterval(-5_400 - Double(index % 3) * 300)
            return TrainingRunSnapshot(
                runID: "preview-completed-\(runNumber)",
                pid: Int32(63_990 + index),
                name: "Language Model Run \(runNumber)",
                script: "train_model.py",
                command: "python train_model.py --run \(runNumber)",
                workingDirectory: "/workspace/model-training",
                lifecycle: .completed,
                evidence: .exact,
                current: 240_000,
                total: 240_000,
                unit: "step",
                cpuPercent: 0,
                memoryPercent: 0,
                gpuPercent: 0,
                startedAt: startedAt,
                updatedAt: finishedAt
            )
        }
    }()

    static let systemResources = SystemResourceSnapshot(
        cpuPercent: 38.2,
        memoryPercent: 61.4,
        gpuPercent: 72.8,
        temperatureCelsius: 64.7,
        thermalState: .nominal
    )

    static let returnPoints: [MetricPoint] = {
        var points: [MetricPoint] = []
        for index in 0..<80 {
            let timestamp = Date().addingTimeInterval(Double(index - 80) * 30)
            let step = Double(index * 3_000)
            let trend = 0.42 + Double(index) * 0.006
            let oscillation = sin(Double(index) / 5.0) * 0.025
            points.append(MetricPoint(timestamp: timestamp, step: step, value: trend + oscillation))
        }
        return points
    }()

    static let lossPoints: [MetricPoint] = {
        var points: [MetricPoint] = []
        for index in 0..<80 {
            let timestamp = Date().addingTimeInterval(Double(index - 80) * 30)
            let step = Double(index * 3_000)
            let value = 0.09 * exp(-Double(index) / 22.0) + 0.002
            points.append(MetricPoint(timestamp: timestamp, step: step, value: value))
        }
        return points
    }()

    static let history: [String: [MetricPoint]] = [
        "validation_accuracy": returnPoints,
        "loss": lossPoints,
    ]
}
