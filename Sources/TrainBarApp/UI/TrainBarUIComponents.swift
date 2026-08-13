import Foundation
import SwiftUI
import TrainBarCore

// MARK: - Shared formatting

enum TrainBarFormatters {
    static func progress(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return "Unknown" }
        return "\(Int((fraction * 100).rounded()))%"
    }

    static func quantity(_ value: Double?, unit: String = "") -> String {
        guard let value, value.isFinite else { return "—" }
        let body: String
        if abs(value.rounded() - value) < 0.0001 {
            body = String(format: "%.0f", value)
        } else if value != 0, abs(value) < 0.01 {
            body = String(format: "%.3g", value)
        } else {
            body = String(format: "%.2f", value)
        }
        return unit.isEmpty ? body : "\(body) \(unit)"
    }

    static func percentage(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return String(format: "%.1f%%", value)
    }

    static func temperature(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return String(format: "%.1f°C", value)
    }

    static func eta(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "Unknown" }
        let rounded = Int(seconds.rounded())
        if rounded < 60 { return "<1m" }
        let hours = rounded / 3_600
        let minutes = (rounded % 3_600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "Unknown" }
        return date.formatted(.relative(presentation: .named))
    }

    static func shortTime(_ date: Date?) -> String {
        guard let date else { return "—" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func dateTime(_ date: Date?) -> String {
        guard let date else { return "—" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

// MARK: - Badges

public struct RunStatusBadge: View {
    public let lifecycle: RunLifecycle
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig

    public init(
        lifecycle: RunLifecycle,
        theme: TrainBarTheme,
        appearance: AppearanceConfig = .default
    ) {
        self.lifecycle = lifecycle
        self.theme = theme
        self.appearance = appearance
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    private var tint: Color {
        switch lifecycle {
        case .running: theme.accent
        case .completed: theme.success
        case .stalled: theme.warning
        case .failed: theme.danger
        case .interrupted: theme.warning
        case .observed: theme.textSecondary
        }
    }

    private var symbol: String {
        switch lifecycle {
        case .running: "play.fill"
        case .completed: "checkmark"
        case .stalled: "pause.fill"
        case .failed: "xmark"
        case .interrupted: "stop.fill"
        case .observed: "eye"
        }
    }

    public var body: some View {
        Label(strings.status(lifecycle).uppercased(), systemImage: symbol)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(theme.isDark ? 0.14 : 0.10), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.34), lineWidth: 0.75))
            .accessibilityLabel(
                strings.isChinese
                    ? "状态 " + strings.status(lifecycle)
                    : "Status " + strings.status(lifecycle)
            )
    }
}

public struct RunEvidenceBadge: View {
    public let evidence: RunEvidence
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig

    public init(
        evidence: RunEvidence,
        theme: TrainBarTheme,
        appearance: AppearanceConfig = .default
    ) {
        self.evidence = evidence
        self.theme = theme
        self.appearance = appearance
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    public var body: some View {
        Text(strings.evidence(evidence))
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .tracking(0.4)
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(theme.surfaceElevated.opacity(theme.isDark ? 0.72 : 0.92), in: Capsule())
            .overlay(Capsule().stroke(theme.border.opacity(0.85), lineWidth: 0.75))
            .accessibilityLabel(
                strings.isChinese
                    ? "证据 " + strings.evidence(evidence)
                    : "Evidence " + strings.evidence(evidence)
            )
            .help(strings.evidenceDescription(evidence))
    }
}

/// Short names that are convenient when the UI is embedded in another module.
public typealias StatusBadge = RunStatusBadge
public typealias EvidenceBadge = RunEvidenceBadge

// MARK: - Cards and progress

struct TrainBarPanel<Content: View>: View {
    let theme: TrainBarTheme
    let content: Content

    init(theme: TrainBarTheme, @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.content = content()
    }

    var body: some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme.glassFill.opacity(theme.glassTintOpacity))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(theme.glassEdge, lineWidth: 0.65)
            )
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [theme.glassHighlight, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 10)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .allowsHitTesting(false)
            }
            .shadow(color: theme.glassShadow, radius: 6, y: 2)
    }
}

struct RunProgressBar: View {
    let progress: Double?
    let theme: TrainBarTheme
    let unknownTitle: String
    let progressTitle: String

    init(
        progress: Double?,
        theme: TrainBarTheme,
        unknownTitle: String = "Progress unknown",
        progressTitle: String = "Progress"
    ) {
        self.progress = progress
        self.theme = theme
        self.unknownTitle = unknownTitle
        self.progressTitle = progressTitle
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(theme.border.opacity(theme.isDark ? 0.56 : 0.72))

                if let progress, progress.isFinite {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [theme.accent, theme.accentSecondary],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: proxy.size.width * min(max(progress, 0), 1))
                } else {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(theme.textTertiary.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityLabel(progress.map { progressTitle + " " + TrainBarFormatters.progress($0) } ?? unknownTitle)
    }
}

struct MetricPill: View {
    let label: String
    let value: String
    let theme: TrainBarTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(theme.textTertiary)
            Text(value)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(theme.surfaceElevated.opacity(theme.isDark ? 0.34 : 0.50), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.border.opacity(theme.isDark ? 0.58 : 0.68), lineWidth: 0.7)
        )
    }
}

public struct EmptyRunStateView: View {
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig

    public init(theme: TrainBarTheme, appearance: AppearanceConfig = .default) {
        self.theme = theme
        self.appearance = appearance
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 29, weight: .light))
                .foregroundStyle(theme.accent)
                .padding(.bottom, 2)
            Text(strings.noTrainingRuns)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(theme.textPrimary)
            Text(strings.emptyRunDescription)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 35)
        .accessibilityElement(children: .combine)
    }
}

public typealias EmptyStateView = EmptyRunStateView
