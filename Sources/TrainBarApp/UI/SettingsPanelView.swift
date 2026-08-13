import SwiftUI
import TrainBarCore

struct SettingsPanelView: View {
    @ObservedObject var store: RunStore
    @State private var draft: TrainBarConfig
    @State private var lastAppliedConfig: TrainBarConfig

    init(store: RunStore) {
        self.store = store
        _draft = State(initialValue: store.config)
        _lastAppliedConfig = State(initialValue: store.config)
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: draft.appearance)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(strings.appearance) {
                    Picker(strings.languageLabel, selection: $draft.appearance.language) {
                        Text(strings.systemLanguage).tag("system")
                        Text(strings.simplifiedChinese).tag("zh-Hans")
                        Text(strings.english).tag("en")
                    }

                    Picker(strings.theme, selection: $draft.appearance.theme) {
                        Text(strings.midnight).tag("midnight")
                        Text(strings.graphite).tag("graphite")
                        Text(strings.light).tag("light")
                    }
                    TextField(strings.accentHex, text: $draft.appearance.accentHex)
                        .font(.system(.body, design: .monospaced))
                    LabeledContent(strings.glassOpacity) {
                        HStack {
                            Slider(value: $draft.appearance.glassOpacity, in: 0.15...1, step: 0.01)
                                .frame(width: 180)
                            Text(draft.appearance.glassOpacity, format: .percent.precision(.fractionLength(0)))
                                .font(.system(.caption, design: .monospaced))
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                    Picker(strings.menuBar, selection: $draft.appearance.menuBarMode) {
                        Text(strings.iconOnly).tag("icon")
                        Text(strings.activeCount).tag("count")
                        Text(strings.progress).tag("progress")
                        Text(strings.countAndProgress).tag("countAndProgress")
                    }
                }

                Section(strings.preview) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(strings.unappliedPreview, systemImage: "eye")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        SettingsPreviewCard(appearance: draft.appearance, strings: strings)
                    }
                }

                Section(strings.resourceBar) {
                    Toggle(strings.showResourceBar, isOn: $draft.appearance.showResourceBar)
                    Toggle(strings.showCPU, isOn: $draft.appearance.showCPU)
                    Toggle(strings.showGPU, isOn: $draft.appearance.showGPU)
                    Toggle(strings.showMemory, isOn: $draft.appearance.showMemory)
                    Toggle(strings.showTemperature, isOn: $draft.appearance.showTemperature)
                }

                Section(strings.taskCardMetrics) {
                    Toggle(strings.cardShowProgress, isOn: $draft.appearance.cardShowProgress)
                    Toggle(strings.cardShowTimeline, isOn: $draft.appearance.cardShowTimeline)
                    Toggle(strings.cardShowEvidence, isOn: $draft.appearance.cardShowEvidence)
                    Toggle(strings.cardShowCPU, isOn: $draft.appearance.cardShowCPU)
                    Toggle(strings.cardShowGPU, isOn: $draft.appearance.cardShowGPU)
                    Toggle(strings.cardShowMemory, isOn: $draft.appearance.cardShowMemory)
                    Toggle(strings.showSpeed, isOn: $draft.appearance.showSpeed)
                    TextField(strings.pinnedMetrics, text: stringList($draft.appearance.pinnedMetrics))
                        .help(strings.pinnedMetricsHelp)
                }

                Section(strings.discovery) {
                    Toggle(strings.autoDiscoverPythonTraining, isOn: $draft.discovery.enabled)
                    LabeledContent(strings.scanEvery) {
                        HStack {
                            TextField("", value: $draft.discovery.scanIntervalSeconds, format: .number)
                                .frame(width: 70)
                            Text(strings.seconds)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(strings.ignoreJupyter, isOn: $draft.discovery.ignoreJupyter)
                    Toggle(strings.groupLauncherChildren, isOn: $draft.discovery.groupChildProcesses)
                    TextField(strings.includeRegex, text: stringList($draft.discovery.includePatterns))
                    TextField(strings.excludeRegex, text: stringList($draft.discovery.excludePatterns))
                }

                Section(strings.monitoring) {
                    Toggle(strings.readTensorBoard, isOn: $draft.monitoring.tensorBoardEnabled)
                    Toggle(strings.keepCompletedRecords, isOn: $draft.monitoring.keepCompletedRuns)
                    LabeledContent(strings.markStalledAfter) {
                        HStack {
                            TextField("", value: $draft.monitoring.staleAfterSeconds, format: .number)
                                .frame(width: 70)
                            Text(strings.seconds)
                                .foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent(strings.historyLimit) {
                        HStack {
                            TextField("", value: $draft.monitoring.historyPointLimit, format: .number)
                                .frame(width: 90)
                            Text(strings.points)
                                .foregroundStyle(.secondary)
                        }
                    }
                    TextField(strings.sdkSocket, text: $draft.monitoring.socketPath)
                        .font(.system(.caption, design: .monospaced))
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack(spacing: 10) {
                Button(strings.showConfig) { store.revealConfig() }
                Button(strings.reload) {
                    store.reloadConfig()
                    draft = store.config
                    lastAppliedConfig = store.config
                }
                Spacer()
                if let error = store.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                } else {
                    Label(
                        isDirty ? strings.unappliedChanges : strings.allChangesApplied,
                        systemImage: isDirty ? "circle.dashed" : "checkmark.circle.fill"
                    )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(strings.revertChanges) { revertDraft() }
                    .disabled(!isDirty)
                Button(strings.applyChanges) { applyDraft() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isDirty)
            }
            .padding(14)
        }
        .frame(width: 560, height: 720)
        .onReceive(store.$config) { value in
            // Preserve an in-progress draft.  Store updates can also be
            // emitted by runtime presentation actions such as Pin/reorder;
            // overwriting here would make unrelated settings edits vanish.
            let wasDirty = draft != lastAppliedConfig
            lastAppliedConfig = value
            if !wasDirty { draft = value }
        }
    }

    private var isDirty: Bool { draft != lastAppliedConfig }

    private func stringList(_ binding: Binding<[String]>) -> Binding<String> {
        Binding(
            get: { binding.wrappedValue.joined(separator: ", ") },
            set: { text in
                binding.wrappedValue = text
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        )
    }

    private func applyDraft() {
        let value = sanitized(draft)
        draft = value
        guard value != store.config else { return }
        if store.updateConfig(value) {
            lastAppliedConfig = value
        }
    }

    private func revertDraft() {
        draft = store.config
        lastAppliedConfig = store.config
    }

    private func sanitized(_ config: TrainBarConfig) -> TrainBarConfig {
        var value = config
        value.appearance.glassOpacity = min(max(value.appearance.glassOpacity, 0.15), 1)
        value.discovery.scanIntervalSeconds = max(value.discovery.scanIntervalSeconds, 1)
        value.monitoring.staleAfterSeconds = max(value.monitoring.staleAfterSeconds, 5)
        value.monitoring.historyPointLimit = max(value.monitoring.historyPointLimit, 10)
        return value
    }
}

private struct SettingsPreviewCard: View {
    let appearance: AppearanceConfig
    let strings: TrainBarStrings

    private var theme: TrainBarTheme {
        TrainBarTheme(
            configValue: appearance.theme,
            accentHex: appearance.accentHex,
            glassOpacity: appearance.glassOpacity
        )
    }

    var body: some View {
        TrainBarPanel(theme: theme) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(strings.appName, systemImage: "waveform.path.ecg")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                    Spacer()
                    Text(strings.status(.running))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.accent)
                }

                if appearance.cardShowProgress {
                    HStack(alignment: .firstTextBaseline) {
                        Text(strings.progress)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                        Spacer()
                        Text("68%")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    RunProgressBar(progress: 0.68, theme: theme)
                }

                if appearance.cardShowTimeline || appearance.cardShowEvidence {
                    HStack(spacing: 8) {
                        if appearance.cardShowTimeline {
                            Text(strings.isChinese ? "开始 14:20 · 持续 18 分钟" : "Started 14:20 · 18 min")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                        }
                        Spacer(minLength: 0)
                        if appearance.cardShowEvidence {
                            Text("SDK")
                                .font(.system(size: 8, weight: .semibold, design: .rounded))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(theme.accent.opacity(0.10), in: Capsule())
                        }
                    }
                }

                if appearance.showResourceBar {
                    HStack(spacing: 6) {
                        if appearance.showCPU { previewMetric(strings.showCPU, "42%") }
                        if appearance.showGPU { previewMetric(strings.showGPU, "61%") }
                        if appearance.showMemory { previewMetric(strings.showMemory, "38%") }
                        if appearance.showTemperature { previewMetric(strings.showTemperature, "62.4°C") }
                    }
                }

                if appearance.cardShowCPU || appearance.cardShowGPU
                    || appearance.cardShowMemory || appearance.showSpeed {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(strings.taskCardMetrics)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.textTertiary)
                        HStack(spacing: 6) {
                            if appearance.cardShowCPU { previewMetric(strings.showCPU, strings.isChinese ? "1.9 核" : "1.9 cores") }
                            if appearance.cardShowGPU { previewMetric(strings.showGPU, "61%") }
                            if appearance.cardShowMemory { previewMetric(strings.showMemory, "8%") }
                            if appearance.showSpeed { previewMetric(strings.showSpeed, "12.4/s") }
                        }
                    }
                }
            }
            .foregroundStyle(theme.textPrimary)
            .padding(12)
        }
    }

    private func previewMetric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .foregroundStyle(theme.textTertiary)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(theme.surfaceElevated.opacity(theme.isDark ? 0.7 : 0.84), in: RoundedRectangle(cornerRadius: 8))
    }
}
