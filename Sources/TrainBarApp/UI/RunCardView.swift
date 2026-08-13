import SwiftUI
import TrainBarCore

public struct RunCardView: View {
    public let run: TrainingRunSnapshot
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig
    /// Optional user-facing position in the primary run list.  The host can
    /// supply this without changing the run snapshot contract.
    public let sequenceNumber: Int?
    public let onOpenDetails: (TrainingRunSnapshot) -> Void
    public let onInterrupt: (TrainingRunSnapshot) -> Void
    public let onRevealScript: (TrainingRunSnapshot) -> Void
    public let isPinnedObserved: Bool
    public let onUnpin: () -> Void

    @State private var isInterruptConfirmationPresented = false

    public init(
        run: TrainingRunSnapshot,
        theme: TrainBarTheme,
        appearance: AppearanceConfig = .default,
        sequenceNumber: Int? = nil,
        onOpenDetails: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onInterrupt: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onRevealScript: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        isPinnedObserved: Bool = false,
        onUnpin: @escaping () -> Void = {}
    ) {
        self.run = run
        self.theme = theme
        self.appearance = appearance
        self.sequenceNumber = sequenceNumber
        self.onOpenDetails = onOpenDetails
        self.onInterrupt = onInterrupt
        self.onRevealScript = onRevealScript
        self.isPinnedObserved = isPinnedObserved
        self.onUnpin = onUnpin
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    private var progressText: String {
        guard let progress = run.progressFraction else { return unknownTitle }
        return TrainBarFormatters.progress(progress)
    }

    private var etaText: String {
        let value = run.estimatedRemainingSeconds
            .map(TrainBarFormatters.eta) ?? strings.unknown
        return strings.eta(value)
    }

    private var isActive: Bool {
        [.running, .stalled, .observed].contains(run.lifecycle)
    }

    private var canRevealInFinder: Bool {
        if let script = run.script, !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return run.workingDirectory != nil || run.logDirectory != nil
    }

    private var displayName: String {
        run.name.isEmpty ? strings.unnamedRun : run.name
    }

    private var unknownTitle: String {
        strings.unknown
    }

    public var body: some View {
        TrainBarPanel(theme: theme) {
            VStack(alignment: .leading, spacing: 12) {
                header

                if appearance.cardShowProgress {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(progressText)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .foregroundStyle(run.progressFraction == nil ? theme.textSecondary : theme.textPrimary)
                            Spacer(minLength: 8)
                            Text(etaText)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                        }
                        RunProgressBar(
                            progress: run.progressFraction,
                            theme: theme,
                            unknownTitle: unknownTitle,
                            progressTitle: strings.progress
                        )
                    }
                }

                if !metricItems.isEmpty {
                    HStack(spacing: 7) {
                        ForEach(Array(metricItems.prefix(3).enumerated()), id: \.offset) { _, item in
                            MetricPill(label: item.label, value: item.value, theme: theme)
                        }
                    }
                }
            }
            .padding(14)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { onOpenDetails(run) }
        .contextMenu {
            Button(strings.openDetails) { onOpenDetails(run) }
            if canRevealInFinder {
                Button(strings.revealInFinder) { onRevealScript(run) }
            }
            if isActive {
                Button(strings.interrupt, role: .destructive) {
                    isInterruptConfirmationPresented = true
                }
            }
            if isPinnedObserved {
                Button(strings.unpinFromPrimary) { onUnpin() }
            }
        }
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
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(strings.opensRunDetails)
    }

    private var metricItems: [(label: String, value: String)] {
        var items: [(String, String)] = []
        for preferred in appearance.pinnedMetrics {
            guard let match = run.metrics.first(where: {
                $0.key.caseInsensitiveCompare(preferred) == .orderedSame
                    || $0.key.lowercased().hasSuffix("/\(preferred.lowercased())")
            }) else { continue }
            items.append((preferred, TrainBarFormatters.quantity(match.value)))
        }
        if appearance.cardShowCPU { items.append((strings.showCPU, strings.cpuCores(run.cpuPercent))) }
        if appearance.cardShowGPU { items.append((strings.showGPU, TrainBarFormatters.percentage(run.gpuPercent))) }
        if appearance.cardShowMemory { items.append((strings.showMemory, TrainBarFormatters.percentage(run.memoryPercent))) }
        if appearance.showSpeed {
            items.append((strings.showSpeed, run.speedPerSecond.map { "\(TrainBarFormatters.quantity($0))/s" } ?? "—"))
        }
        return items
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                if let sequenceNumber {
                    Text("#\(sequenceNumber)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.textTertiary)
                        .frame(minWidth: 22, minHeight: 20)
                        .background(theme.surfaceElevated.opacity(0.34), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(theme.border.opacity(0.54), lineWidth: 0.7)
                        )
                        .accessibilityLabel(sequenceAccessibilityLabel(sequenceNumber))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    HStack(spacing: 6) {
                        Text(pidTitle)
                        if let script = run.script, !script.isEmpty {
                            Text("•")
                            Text(script)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundStyle(theme.textTertiary)
                    if isActive && appearance.cardShowTimeline {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(startDurationText(now: context.date))
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                }
            }
            Spacer(minLength: 4)
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: 5) {
                    RunStatusBadge(lifecycle: run.lifecycle, theme: theme, appearance: appearance)
                    if appearance.cardShowEvidence {
                        RunEvidenceBadge(evidence: run.evidence, theme: theme, appearance: appearance)
                    }
                }
                VStack(spacing: 4) {
                    if canRevealInFinder {
                        Button { onRevealScript(run) } label: {
                            Image(systemName: "folder")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .frame(width: 21, height: 21)
                                .background(theme.surfaceElevated.opacity(0.34), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(theme.border.opacity(0.58), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(strings.revealScript)
                        .accessibilityLabel(strings.revealScript)
                    }
                    if isActive {
                        Button(role: .destructive) {
                            isInterruptConfirmationPresented = true
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(theme.danger)
                                .frame(width: 21, height: 21)
                                .background(theme.danger.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(theme.danger.opacity(0.52), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(strings.interrupt)
                        .accessibilityLabel(strings.interrupt)
                    }
                }
            }
        }
    }

    private var pidTitle: String {
        strings.pid(run.pid)
    }

    private var cancelTitle: String { strings.cancel }

    private func sequenceAccessibilityLabel(_ value: Int) -> String {
        strings.isChinese ? "第 \(value) 个任务" : "Run \(value)"
    }

    private func startDurationText(now: Date) -> String {
        strings.start + " " + TrainBarFormatters.shortTime(run.startedAt)
            + " · " + strings.duration + " " + strings.formattedDuration(run.duration(at: now))
    }

    private var interruptConfirmationMessage: String {
        strings.isChinese
            ? "TrainBar 将向 PID \(run.pid) 发送中断请求。"
            : "TrainBar will send an interrupt request to PID \(run.pid)."
    }
}
