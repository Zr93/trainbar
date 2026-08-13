import SwiftUI
import Charts
import TrainBarCore

/// A dashboard for one run. History is passed in by the host so the view
/// remains independent from the process collector and any RunStore.
public struct DetailDashboardView: View {
    public let run: TrainingRunSnapshot
    public let metricHistory: [String: [MetricPoint]]
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig
    public let onInterrupt: (TrainingRunSnapshot) -> Void
    public let onRevealScript: (TrainingRunSnapshot) -> Void

    @State private var isInterruptConfirmationPresented = false

    public init(
        run: TrainingRunSnapshot,
        metricHistory: [String: [MetricPoint]],
        theme: TrainBarTheme,
        appearance: AppearanceConfig = .default,
        onInterrupt: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onRevealScript: @escaping (TrainingRunSnapshot) -> Void = { _ in }
    ) {
        self.run = run
        self.metricHistory = metricHistory
        self.theme = theme
        self.appearance = appearance
        self.onInterrupt = onInterrupt
        self.onRevealScript = onRevealScript
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    private var displayName: String {
        run.name.isEmpty ? strings.unnamedRun : run.name
    }

    private var unknownTitle: String {
        strings.unknown
    }

    private var progressText: String {
        guard let progress = run.progressFraction else { return unknownTitle }
        return TrainBarFormatters.progress(progress)
    }

    private var isActive: Bool {
        [.running, .stalled, .observed].contains(run.lifecycle)
    }

    private var canRevealInFinder: Bool {
        if let script = run.script, !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return run.workingDirectory != nil || run.logDirectory != nil
    }

    private var metricNames: [String] {
        metricHistory.keys.sorted { left, right in
            let leftRank = pinnedRank(left)
            let rightRank = pinnedRank(right)
            if leftRank != rightRank { return leftRank < rightRank }
            return left.localizedStandardCompare(right) == .orderedAscending
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                progressPanel
                if appearance.cardShowCPU || appearance.cardShowGPU
                    || appearance.cardShowMemory || appearance.showSpeed {
                    metricSummary
                }
                metadataPanel
                metricsSection
            }
            .padding(22)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .background(.ultraThinMaterial)
        .background(
            LinearGradient(
                colors: [theme.canvas, theme.surface.opacity(0.86), theme.canvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .preferredColorScheme(theme.colorScheme)
        .confirmationDialog(
            strings.interruptConfirmation(for: displayName),
            isPresented: $isInterruptConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(strings.interrupt, role: .destructive) { onInterrupt(run) }
            Button(cancelTitle, role: .cancel) {}
        } message: {
            Text(interruptConfirmationMessage)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(displayName)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 8) {
                    Text(pidTitle)
                    Text("•")
                    Text(strings.status(run.lifecycle))
                    if let script = run.script, !script.isEmpty {
                        Text("•")
                        Text(script)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 10)
            HStack(alignment: .top, spacing: 9) {
                VStack(alignment: .trailing, spacing: 7) {
                    RunStatusBadge(lifecycle: run.lifecycle, theme: theme, appearance: appearance)
                    RunEvidenceBadge(evidence: run.evidence, theme: theme, appearance: appearance)
                }
                VStack(spacing: 6) {
                    if canRevealInFinder {
                        Button { onRevealScript(run) } label: {
                            Label(strings.revealScript, systemImage: "folder")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(theme.surfaceElevated.opacity(0.78), in: Capsule())
                                .overlay(Capsule().stroke(theme.border.opacity(0.72), lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                        .help(strings.revealScript)
                    }
                    if isActive {
                        Button(role: .destructive) {
                            isInterruptConfirmationPresented = true
                        } label: {
                            Label(strings.interrupt, systemImage: "xmark")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(theme.danger, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(strings.interrupt)
                    }
                }
            }
        }
    }

    private var progressPanel: some View {
        TrainBarPanel(theme: theme) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .firstTextBaseline) {
                    Text(strings.progress)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Text(progressText)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundStyle(run.progressFraction == nil ? theme.textSecondary : theme.accent)
                }

                RunProgressBar(
                    progress: run.progressFraction,
                    theme: theme,
                    unknownTitle: unknownTitle,
                    progressTitle: strings.progress
                )

                HStack(spacing: 18) {
                    detailValue(label: strings.current, value: TrainBarFormatters.quantity(run.current, unit: run.unit))
                    detailValue(label: strings.target, value: TrainBarFormatters.quantity(run.total, unit: run.unit))
                    detailValue(
                        label: strings.eta,
                        value: run.estimatedRemainingSeconds.map(TrainBarFormatters.eta) ?? strings.unknown
                    )
                }

                commandBlock

                if let message = run.message, !message.isEmpty {
                    Label(message, systemImage: "info.circle")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(3)
                }
            }
            .padding(16)
        }
    }

    private var commandBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(strings.command)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(0.65)
                .foregroundStyle(theme.textTertiary)
            Text(run.command.isEmpty ? strings.commandUnavailable : run.command)
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(4)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(theme.canvas.opacity(theme.isDark ? 0.46 : 0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(theme.border.opacity(0.55), lineWidth: 0.7)
                )
        }
    }

    private var metricSummary: some View {
        HStack(spacing: 9) {
            if appearance.cardShowCPU {
                MetricPill(label: strings.showCPU, value: strings.cpuCores(run.cpuPercent), theme: theme)
            }
            if appearance.cardShowGPU {
                MetricPill(label: strings.showGPU, value: TrainBarFormatters.percentage(run.gpuPercent), theme: theme)
            }
            if appearance.cardShowMemory {
                MetricPill(label: strings.showMemory, value: TrainBarFormatters.percentage(run.memoryPercent), theme: theme)
            }
            if appearance.showSpeed {
                MetricPill(label: strings.showSpeed, value: run.speedPerSecond.map { TrainBarFormatters.quantity($0) + "/s" } ?? "—", theme: theme)
            }
        }
    }

    private func pinnedRank(_ name: String) -> Int {
        appearance.pinnedMetrics.firstIndex(where: {
            name.caseInsensitiveCompare($0) == .orderedSame
                || name.lowercased().hasSuffix("/\($0.lowercased())")
        }) ?? Int.max
    }

    private var metadataPanel: some View {
        TrainBarPanel(theme: theme) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 10) {
                    Text(strings.runDetails)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(theme.textTertiary)
                    detailRow(label: strings.start, value: TrainBarFormatters.dateTime(run.startedAt))
                    detailRow(label: strings.duration, value: strings.formattedDuration(run.duration(at: context.date)))
                    if let endedAt = run.endedAt {
                        detailRow(label: strings.end, value: TrainBarFormatters.dateTime(endedAt))
                    }
                    detailRow(label: strings.updated, value: run.updatedAt.formatted(date: .abbreviated, time: .standard))
                    detailRow(label: strings.workingDirectory, value: run.workingDirectory ?? unknownTitle, monospaced: true)
                    if let parentPID = run.parentPID {
                        detailRow(label: strings.parentPID, value: String(parentPID), monospaced: true)
                    }
                    if !run.childPIDs.isEmpty {
                        detailRow(label: strings.childPIDs, value: run.childPIDs.map(String.init).joined(separator: ", "), monospaced: true)
                    }
                }
                .padding(16)
            }
        }
    }

    @ViewBuilder
    private var metricsSection: some View {
        if metricNames.isEmpty {
            TrainBarPanel(theme: theme) {
                VStack(spacing: 9) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 23, weight: .light))
                        .foregroundStyle(theme.textTertiary)
                    Text(strings.noMetricHistory)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Text(strings.metricHistoryHint)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(strings.metrics)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(0.7)
                    .foregroundStyle(theme.textTertiary)
                ForEach(Array(metricNames.enumerated()), id: \.element) { index, name in
                    metricChart(name: name, color: theme.chartColor(at: index))
                }
            }
        }
    }

    private func metricChart(name: String, color: Color) -> some View {
        let points = (metricHistory[name] ?? []).sorted { $0.timestamp < $1.timestamp }
        let axisTimeTitle = strings.isChinese ? "时间" : "Time"
        return TrainBarPanel(theme: theme) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(color).frame(width: 7, height: 7)
                    Text(name)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Text(metricSamplesTitle(points.count))
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundStyle(theme.textTertiary)
                }

                if points.isEmpty {
                    Text(strings.noSamples)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 100, alignment: .center)
                } else {
                    Chart {
                        ForEach(points) { point in
                            LineMark(
                                x: .value(axisTimeTitle, point.timestamp),
                                y: .value(name, point.value)
                            )
                            .foregroundStyle(color)
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))

                            if points.count == 1 {
                                PointMark(
                                    x: .value(axisTimeTitle, point.timestamp),
                                    y: .value(name, point.value)
                                )
                                .foregroundStyle(color)
                            }
                        }
                    }
                    .frame(height: 155)
                    .chartXAxis {
                        AxisMarks(values: .automatic) { value in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                                .foregroundStyle(theme.border.opacity(0.62))
                            AxisValueLabel {
                                if let date = value.as(Date.self) {
                                    Text(date, format: .dateTime.hour().minute())
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(theme.textTertiary)
                                }
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                                .foregroundStyle(theme.border.opacity(0.62))
                            AxisValueLabel()
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private func detailValue(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(0.55)
                .foregroundStyle(theme.textTertiary)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label)
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(theme.textSecondary)
            Spacer(minLength: 5)
            Text(value)
                .font(.system(size: 11, weight: .regular, design: monospaced ? .monospaced : .rounded))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.trailing)
        }
    }

    private var pidTitle: String {
        strings.pid(run.pid)
    }

    private var cancelTitle: String { strings.cancel }

    private var interruptConfirmationMessage: String {
        strings.isChinese
            ? "TrainBar 将向 PID \(run.pid) 发送中断请求。"
            : "TrainBar will send an interrupt request to PID \(run.pid)."
    }

    private func metricSamplesTitle(_ count: Int) -> String {
        strings.metricSamples(count)
    }
}
