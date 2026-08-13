import Foundation
import TrainBarCore

/// Lightweight runtime copy for the menu-bar UI.
///
/// TrainBar deliberately keeps this small and dependency-free: the selected
/// language lives in `AppearanceConfig`, so every view can construct a value
/// from the appearance it already receives. `system` resolves once when this
/// value is created; an app/view refresh therefore follows a language change
/// without a global notification or a localization bundle.
public struct TrainBarStrings: Sendable {
    /// The resolved language (`zh-Hans` or `en`).
    public let language: String

    /// Convenience flag for callers that need to localize a compound string.
    public var isChinese: Bool { language == "zh-Hans" }

    public init(appearance: AppearanceConfig = .default) {
        language = Self.resolve(appearance.language)
    }

    private static func resolve(_ value: String) -> String {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "zh", "zh-cn", "zh-hans", "zh-sg":
            return "zh-Hans"
        case "en", "en-us", "en-gb", "en-au", "en-ca":
            return "en"
        case "system", "":
            return systemLanguageIsChinese ? "zh-Hans" : "en"
        default:
            // Unknown future values should not make the UI blank. Falling
            // back to the system language also keeps old config files safe.
            return systemLanguageIsChinese ? "zh-Hans" : "en"
        }
    }

    private static var systemLanguageIsChinese: Bool {
        let identifier = (Locale.preferredLanguages.first ?? Locale.current.identifier)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        return identifier == "zh" || identifier.hasPrefix("zh-")
    }

    // MARK: - App and menu

    public var appName: String { "TrainBar" }
    public var preview: String { isChinese ? "预览" : "Preview" }
    public var unknown: String { isChinese ? "未知" : "Unknown" }
    public var settings: String { isChinese ? "设置" : "Settings" }
    public var openSettings: String { isChinese ? "打开设置" : "Open settings" }
    public var waitingForLocalJobs: String { isChinese ? "等待本地任务" : "Waiting for local jobs" }
    public var observed: String { isChinese ? "已观测" : "Observed" }
    /// Heading used by the secondary observed-process disclosure.
    public var observedSection: String { isChinese ? "已观测任务" : "Observed" }
    public var observedRuns: String { observedSection }
    public var active: String { isChinese ? "运行中" : "active" }
    public var run: String { isChinese ? "任务" : "run" }
    public var runs: String { isChinese ? "任务" : "runs" }

    public func summary(activeCount: Int, totalCount: Int) -> String {
        guard totalCount > 0 else { return waitingForLocalJobs }
        if activeCount == 0 {
            return isChinese ? "已观测 \(totalCount) 个任务" : "\(totalCount) \(totalCount == 1 ? "run" : "runs") observed"
        }
        if isChinese { return "\(activeCount) 个运行中 · 共 \(totalCount) 个" }
        return "\(activeCount) active \(activeCount == 1 ? "run" : "runs") · \(totalCount) total"
    }

    // MARK: - Run cards and details

    public var openDetails: String { isChinese ? "打开详情" : "Open Details" }
    public var opensRunDetails: String { isChinese ? "打开任务详情" : "Opens run details" }
    public var unnamedRun: String { isChinese ? "未命名任务" : "Unnamed run" }
    public var commandUnavailable: String { isChinese ? "命令不可用" : "Command unavailable" }
    public var progress: String { isChinese ? "进度" : "Progress" }
    public var current: String { isChinese ? "当前" : "Current" }
    public var target: String { isChinese ? "目标" : "Target" }
    public var eta: String { isChinese ? "预计剩余" : "ETA" }
    public var command: String { isChinese ? "命令" : "COMMAND" }
    public var runDetails: String { isChinese ? "任务详情" : "RUN DETAILS" }
    public var updated: String { isChinese ? "更新时间" : "Updated" }
    public var started: String { isChinese ? "开始时间" : "Started" }
    public var workingDirectory: String { isChinese ? "工作目录" : "Working directory" }
    public var parentPID: String { isChinese ? "父进程 PID" : "Parent PID" }
    public var childPIDs: String { isChinese ? "子进程 PID" : "Child PIDs" }
    public var metrics: String { isChinese ? "指标" : "METRICS" }
    public var start: String { isChinese ? "开始" : "Start" }
    public var duration: String { isChinese ? "持续" : "Duration" }
    public var end: String { isChinese ? "结束" : "End" }
    public var startTime: String { start }
    public var endTime: String { end }
    public var durationTime: String { duration }
    public var noExplicitTraining: String {
        isChinese ? "暂无明确训练任务" : "No explicit training runs"
    }
    public var noObservedRuns: String {
        isChinese ? "暂无已观测任务" : "No observed runs"
    }
    public var pinHint: String {
        isChinese ? "可在下方已观测任务中 Pin 到一级。" : "Pin an observed process below to promote it here."
    }
    public var primaryTraining: String { isChinese ? "明确训练" : "Training" }
    public var pinToPrimary: String { isChinese ? "Pin 到一级" : "Pin to primary" }
    public var unpinFromPrimary: String { isChinese ? "取消 Pin" : "Unpin" }
    public var pin: String { pinToPrimary }
    public var unpin: String { unpinFromPrimary }
    public var dragToReorder: String {
        isChinese ? "拖动排序" : "Drag to reorder"
    }
    public var noMetricHistory: String { isChinese ? "暂无指标历史" : "No metric history" }
    public var metricHistoryHint: String {
        isChinese ? "任务提供指标后，这里会显示采样数据。" : "Metric samples will appear when this run exposes them."
    }
    public var noSamples: String { isChinese ? "暂无采样" : "No samples" }
    public var noTrainingRuns: String { isChinese ? "暂无训练任务" : "No training runs" }
    public var emptyRunDescription: String {
        isChinese ? "TrainBar 会在观测到本地任务后\n将其显示在这里。" : "TrainBar will show local jobs here\nas soon as they are observed."
    }
    public var unavailableRun: String { isChinese ? "任务不可用" : "Run unavailable" }
    public var unavailableRunDescription: String {
        isChinese ? "进程可能已结束，或已从 TrainBar 中移除。" : "The process may have ended or been removed from TrainBar."
    }

    public func eta(_ value: String) -> String {
        isChinese ? "预计 \(value)" : "ETA \(value)"
    }

    public func pid(_ value: Int32) -> String {
        isChinese ? "进程 \(value)" : "PID \(value)"
    }

    public func cpuCores(_ percent: Double?) -> String {
        guard let percent, percent.isFinite, percent >= 0 else { return "—" }
        let cores = percent / 100
        return String(format: isChinese ? "%.1f 核" : "%.1f cores", cores)
    }

    public func metricSamples(_ count: Int) -> String {
        isChinese ? "\(count) 个样本" : "\(count) samples"
    }

    /// Compact elapsed-time text for cards and metadata. The labels around
    /// this value are localized by the caller; units stay short enough for
    /// the menu-bar layout.
    public func formattedDuration(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return unknown }
        let rounded = Int(seconds.rounded())
        if rounded < 60 {
            return isChinese ? "不到 1 分钟" : "<1m"
        }
        let hours = rounded / 3_600
        let minutes = (rounded % 3_600) / 60
        if hours > 0 {
            return isChinese ? "\(hours) 小时 \(minutes) 分钟" : "\(hours)h \(minutes)m"
        }
        return isChinese ? "\(minutes) 分钟" : "\(minutes)m"
    }

    // MARK: - Status and evidence

    public func status(_ lifecycle: RunLifecycle) -> String {
        if !isChinese { return lifecycle.displayName }
        switch lifecycle {
        case .observed: return "已观测"
        case .running: return "运行中"
        case .stalled: return "已停滞"
        case .completed: return "已完成"
        case .failed: return "失败"
        case .interrupted: return "已中断"
        }
    }

    public func evidence(_ evidence: RunEvidence) -> String {
        switch evidence {
        case .process: return isChinese ? "自动发现" : "DISCOVERED"
        case .inferred: return "TENSORBOARD"
        case .exact: return "SDK"
        }
    }

    public func evidenceDescription(_ evidence: RunEvidence) -> String {
        switch evidence {
        case .process:
            return isChinese
                ? "仅从本机 Python 进程自动发现；尚未读取到训练指标。"
                : "Discovered from a local Python process; no training metrics are available yet."
        case .inferred:
            return isChinese
                ? "已从 TensorBoard event 文件读取训练进度和指标。"
                : "Training progress and metrics were read from TensorBoard event files."
        case .exact:
            return isChinese
                ? "训练代码通过 TrainBar SDK 主动上报精确状态。"
                : "The training code reports exact state through the TrainBar SDK."
        }
    }

    // MARK: - Settings

    public var appearance: String { isChinese ? "外观" : "Appearance" }
    public var theme: String { isChinese ? "主题" : "Theme" }
    public var midnight: String { isChinese ? "午夜" : "Midnight" }
    public var graphite: String { isChinese ? "石墨" : "Graphite" }
    public var light: String { isChinese ? "浅色" : "Light" }
    public var accentHex: String { isChinese ? "强调色十六进制" : "Accent hex" }
    public var glassOpacity: String { isChinese ? "玻璃不透明度" : "Glass opacity" }
    public var menuBar: String { isChinese ? "菜单栏" : "Menu bar" }
    public var iconOnly: String { isChinese ? "仅图标" : "Icon only" }
    public var activeCount: String { isChinese ? "运行中数量" : "Active count" }
    public var countAndProgress: String { isChinese ? "数量 + 进度" : "Count + progress" }
    public var languageLabel: String { isChinese ? "语言" : "Language" }
    public var systemLanguage: String { isChinese ? "跟随系统" : "System" }
    public var simplifiedChinese: String { "简体中文" }
    public var english: String { "English" }
    public var resourceBar: String { isChinese ? "固定资源栏" : "Pinned resource bar" }
    public var showResourceBar: String { isChinese ? "显示资源固定栏" : "Show resource bar" }
    public var showCPU: String { "CPU" }
    public var showGPU: String { "GPU" }
    public var showMemory: String { isChinese ? "内存" : "Memory" }
    public var showTemperature: String { isChinese ? "芯片温度" : "Chip temperature" }
    public var temperatureShort: String { isChinese ? "温度" : "TEMP" }
    public var thermalNominal: String { isChinese ? "正常" : "Normal" }
    public var thermalFair: String { isChinese ? "偏热" : "Warm" }
    public var thermalSerious: String { isChinese ? "较热" : "Hot" }
    public var thermalCritical: String { isChinese ? "过热" : "Critical" }
    public var thermalUnknown: String { isChinese ? "不可用" : "Unavailable" }
    public var showSpeed: String { isChinese ? "速度" : "Speed" }
    public var taskCardMetrics: String { isChinese ? "任务卡片指标" : "Task card metrics" }
    public var cardShowCPU: String { isChinese ? "任务 CPU（多核）" : "Run CPU (multi-core)" }
    public var cardShowGPU: String { isChinese ? "任务 GPU" : "Run GPU" }
    public var cardShowMemory: String { isChinese ? "任务内存" : "Run memory" }
    public var cardShowProgress: String { isChinese ? "进度与预计时间" : "Progress and ETA" }
    public var cardShowTimeline: String { isChinese ? "开始与持续时间" : "Start time and duration" }
    public var cardShowEvidence: String { isChinese ? "数据来源标签" : "Data source badge" }
    public var pinnedMetrics: String { isChinese ? "固定指标" : "Pinned metrics" }
    public var pinnedMetricsHelp: String {
        isChinese ? "以逗号分隔指标名称，按显示顺序排列。" : "Comma-separated metric names, in display order."
    }

    public var discovery: String { isChinese ? "发现" : "Discovery" }
    public var autoDiscoverPythonTraining: String {
        isChinese ? "自动发现 Python 训练任务" : "Automatically discover Python training"
    }
    public var scanEvery: String { isChinese ? "扫描间隔" : "Scan every" }
    public var seconds: String { isChinese ? "秒" : "seconds" }
    public var ignoreJupyter: String { isChinese ? "忽略 Jupyter 内核" : "Ignore Jupyter kernels" }
    public var groupLauncherChildren: String {
        isChinese ? "合并启动器子进程" : "Group launcher child processes"
    }
    public var includeRegex: String { isChinese ? "包含正则表达式" : "Include regex" }
    public var excludeRegex: String { isChinese ? "排除正则表达式" : "Exclude regex" }

    public var monitoring: String { isChinese ? "监控" : "Monitoring" }
    public var readTensorBoard: String { isChinese ? "读取 TensorBoard 事件文件" : "Read TensorBoard event files" }
    public var markStalledAfter: String { isChinese ? "停滞判定时间" : "Mark stalled after" }
    public var historyLimit: String { isChinese ? "历史记录上限" : "History limit" }
    public var points: String { isChinese ? "点" : "Points" }
    public var sdkSocket: String { isChinese ? "SDK 套接字" : "SDK socket" }
    public var keepCompletedRuns: String { isChinese ? "保留已完成记录" : "Keep completed runs" }
    public var keepCompletedRecords: String { isChinese ? "保留完成记录" : "Keep completed records" }

    public var showConfig: String { isChinese ? "显示 config.json" : "Show config.json" }
    public var revealInFinder: String { isChinese ? "在 Finder 中显示" : "Reveal in Finder" }
    public var finder: String { "Finder" }
    public var reload: String { isChinese ? "重新加载" : "Reload" }
    public var autoSaved: String { isChinese ? "已应用" : "Applied" }
    public var save: String { isChinese ? "保存" : "Save" }
    public var unappliedPreview: String { isChinese ? "未应用预览" : "Unapplied preview" }
    public var unappliedChanges: String { isChinese ? "有未应用更改" : "Unapplied changes" }
    public var allChangesApplied: String { isChinese ? "所有更改已应用" : "All changes applied" }
    public var apply: String { isChinese ? "应用" : "Apply" }
    public var applyChanges: String { apply }
    public var revertChanges: String { isChinese ? "撤销更改" : "Revert" }
    public var discardChanges: String { isChinese ? "放弃更改" : "Discard" }

    // MARK: - Run actions and confirmations

    public var interrupt: String { isChinese ? "中断" : "Interrupt" }
    public var archive: String { isChinese ? "归档" : "Archive" }
    public var completedTasks: String { isChinese ? "完成的任务" : "Completed runs" }
    public var archiveEmpty: String { isChinese ? "没有可归档的任务" : "No completed runs to archive" }
    public var clearHistory: String { isChinese ? "清除历史" : "Clear history" }
    public var clearAllRecords: String { isChinese ? "清除记录" : "Clear records" }
    public var clear: String { isChinese ? "清除" : "Clear" }
    public var cancel: String { isChinese ? "取消" : "Cancel" }
    public var quitTrainBar: String { isChinese ? "退出 TrainBar" : "Quit TrainBar" }
    public var quit: String { quitTrainBar }
    public var exit: String { isChinese ? "退出" : "Exit" }
    public var revealScript: String { isChinese ? "在 Finder 中显示脚本" : "Reveal script in Finder" }

    public var quitConfirmation: String {
        isChinese ? "确定要退出 TrainBar 吗？" : "Are you sure you want to quit TrainBar?"
    }
    public var archiveConfirmation: String {
        isChinese ? "确定要归档此任务吗？" : "Are you sure you want to archive this run?"
    }
    public var clearHistoryConfirmation: String {
        isChinese ? "确定要清除此任务的历史记录吗？" : "Are you sure you want to clear this run's history?"
    }
    public var interruptConfirmation: String {
        isChinese ? "确定要中断此任务吗？" : "Are you sure you want to interrupt this run?"
    }

    public func archiveConfirmation(for runName: String) -> String {
        isChinese ? "确定要归档“\(runName)”吗？" : "Are you sure you want to archive “\(runName)”?"
    }

    public func clearHistoryConfirmation(for runName: String) -> String {
        isChinese ? "确定要清除“\(runName)”的历史记录吗？" : "Are you sure you want to clear the history for “\(runName)”?"
    }

    public func interruptConfirmation(for runName: String) -> String {
        isChinese ? "确定要中断“\(runName)”吗？" : "Are you sure you want to interrupt “\(runName)”?"
    }

    // MARK: - Key lookup for small/embedded views

    /// Resolve a named key without requiring every small host view to carry a
    /// large switch. Unknown keys intentionally fall back to the key itself,
    /// which is useful while adding a new copy string and avoids an empty UI.
    public func text(_ key: String) -> String {
        switch key {
        case "appName", "trainbar": appName
        case "preview": preview
        case "unknown": unknown
        case "settings": settings
        case "openSettings": openSettings
        case "waitingForLocalJobs": waitingForLocalJobs
        case "observed", "observedSection", "observedRuns": observedSection
        case "openDetails": openDetails
        case "opensRunDetails": opensRunDetails
        case "unnamedRun": unnamedRun
        case "commandUnavailable": commandUnavailable
        case "progress": progress
        case "current": current
        case "target": target
        case "eta": eta
        case "command": command
        case "runDetails": runDetails
        case "updated": updated
        case "started": started
        case "workingDirectory": workingDirectory
        case "parentPID": parentPID
        case "childPIDs": childPIDs
        case "metrics": metrics
        case "start", "startTime": start
        case "duration", "durationTime": duration
        case "end", "endTime": end
        case "noExplicitTraining": noExplicitTraining
        case "noObservedRuns": noObservedRuns
        case "pinHint": pinHint
        case "primaryTraining": primaryTraining
        case "pin", "pinToPrimary": pinToPrimary
        case "unpin", "unpinFromPrimary": unpinFromPrimary
        case "dragToReorder": dragToReorder
        case "noMetricHistory": noMetricHistory
        case "metricHistoryHint": metricHistoryHint
        case "noSamples": noSamples
        case "noTrainingRuns": noTrainingRuns
        case "emptyRunDescription": emptyRunDescription
        case "appearance": appearance
        case "theme": theme
        case "midnight": midnight
        case "graphite": graphite
        case "light": light
        case "accentHex": accentHex
        case "glassOpacity": glassOpacity
        case "menuBar": menuBar
        case "iconOnly": iconOnly
        case "activeCount": activeCount
        case "countAndProgress": countAndProgress
        case "language", "languageLabel": languageLabel
        case "system", "systemLanguage": systemLanguage
        case "zh-Hans", "simplifiedChinese": simplifiedChinese
        case "en", "english": english
        case "resourceBar": resourceBar
        case "showResourceBar": showResourceBar
        case "showCPU": showCPU
        case "showGPU": showGPU
        case "showMemory": showMemory
        case "showTemperature": showTemperature
        case "showSpeed": showSpeed
        case "taskCardMetrics": taskCardMetrics
        case "pinnedMetrics": pinnedMetrics
        case "discovery": discovery
        case "monitoring": monitoring
        case "keepCompletedRuns", "keepCompletedRecords": keepCompletedRecords
        case "showConfig": showConfig
        case "revealInFinder": revealInFinder
        case "reload": reload
        case "autoSaved": autoSaved
        case "unappliedPreview": unappliedPreview
        case "unappliedChanges": unappliedChanges
        case "allChangesApplied": allChangesApplied
        case "apply", "applyChanges": applyChanges
        case "revertChanges": revertChanges
        case "discardChanges": discardChanges
        case "interrupt": interrupt
        case "archive": archive
        case "completedTasks": completedTasks
        case "archiveEmpty": archiveEmpty
        case "clear", "clearHistory": clearHistory
        case "clearAllRecords": clearAllRecords
        case "cancel": cancel
        case "quit", "quitTrainBar": quitTrainBar
        case "revealScript": revealScript
        case "quitConfirmation": quitConfirmation
        case "archiveConfirmation": archiveConfirmation
        case "clearHistoryConfirmation": clearHistoryConfirmation
        case "interruptConfirmation": interruptConfirmation
        default: key
        }
    }
}
