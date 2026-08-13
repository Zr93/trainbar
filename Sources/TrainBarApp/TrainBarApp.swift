import AppKit
import SwiftUI
import TrainBarCore

@main
@MainActor
struct TrainBarApplication: App {
    @StateObject private var store = RunStore()

    var body: some Scene {
        MenuBarExtra {
            MenuPopoverHost(store: store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        WindowGroup("TrainBar Run", for: String.self) { $runID in
            DetailRunHost(runID: runID, store: store)
        }
        .defaultSize(width: 820, height: 720)
        .windowResizability(.contentMinSize)

        Settings {
            SettingsPanelView(store: store)
        }
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var store: RunStore
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 4) {
            if isIconOnly {
                // Keep icon-only mode visibly identifiable even if the
                // custom mark cannot render in a status-item template slot.
                Image(systemName: store.activeRunCount > 0 ? "waveform.path.ecg" : "waveform")
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(.primary)
                    .imageScale(.medium)
                    .accessibilityLabel(iconAccessibilityLabel)
            } else {
                TrainBarMark(active: store.activeRunCount > 0)
                    .frame(width: 17, height: 17)
                Text(labelText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
            }
        }
        .background {
            StatusItemContextMenuInstaller(
                settingsTitle: strings.settings,
                quitTitle: strings.quitTrainBar,
                onSettings: {
                    openSettings()
                    NSApp.activate(ignoringOtherApps: true)
                },
                onQuit: { NSApp.terminate(nil) }
            )
            .frame(width: 1, height: 1)
        }
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: store.config.appearance)
    }

    private var labelText: String {
        let count = store.activeRunCount
        let prefix = strings.isChinese ? "训练" : "Train"
        let semanticCount = prefix + " " + String(count)
        switch store.config.appearance.menuBarMode.lowercased() {
        case "count", "activecount":
            return semanticCount
        case "progress":
            if let progress = store.menuBarProgress {
                return semanticCount + " · " + String(Int((progress * 100).rounded())) + "%"
            } else {
                return semanticCount
            }
        default:
            if let progress = store.menuBarProgress {
                return semanticCount + " · " + String(Int((progress * 100).rounded())) + "%"
            } else {
                return semanticCount
            }
        }
    }

    private var isIconOnly: Bool {
        ["icon", "icononly", "icon_only"].contains(store.config.appearance.menuBarMode.lowercased())
    }

    private var iconAccessibilityLabel: String {
        strings.isChinese ? "TrainBar 训练任务" : "TrainBar training runs"
    }
}

private struct MenuPopoverHost: View {
    @ObservedObject var store: RunStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        MenuPopoverView(
            primaryRuns: store.primaryRuns,
            observedRuns: store.observedRuns,
            archivedRuns: store.archivedRuns,
            systemResources: store.systemResources,
            theme: theme,
            appearance: store.config.appearance,
            onOpenDetails: { run in
                openWindow(value: run.runID)
                NSApp.activate(ignoringOtherApps: true)
            },
            onOpenSettings: {
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            },
            onInterrupt: { run in store.interrupt(run) },
            onRevealScript: { run in store.revealScript(run) },
            onClearArchive: { store.clearArchive() },
            onRemoveArchivedRun: { run in
                store.removeArchivedRun(id: run.runID)
            },
            onQuit: { NSApp.terminate(nil) },
            onSwapPrimary: { sourceID, targetID in
                store.swapPrimaryRun(sourceID: sourceID, targetID: targetID)
            },
            onPinToPrimary: { run in store.pinToPrimary(run) },
            onUnpinFromPrimary: { run in store.unpinFromPrimary(run) }
        )
    }

    private var theme: TrainBarTheme {
        let appearance = store.config.appearance
        return TrainBarTheme(
            configValue: appearance.theme,
            accentHex: appearance.accentHex,
            glassOpacity: appearance.glassOpacity
        )
    }
}

private struct DetailRunHost: View {
    let runID: String?
    @ObservedObject var store: RunStore

    var body: some View {
        if let runID, let run = store.run(id: runID) {
            DetailDashboardView(
                run: run,
                metricHistory: store.history(runID: runID),
                theme: theme,
                appearance: store.config.appearance,
                onInterrupt: { run in store.interrupt(run) },
                onRevealScript: { run in store.revealScript(run) }
            )
            .frame(minWidth: 560, minHeight: 460)
        } else {
            ContentUnavailableView(
                strings.unavailableRun,
                systemImage: "waveform.path.ecg.rectangle",
                description: Text(strings.unavailableRunDescription)
            )
            .frame(minWidth: 560, minHeight: 460)
        }
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: store.config.appearance)
    }

    private var theme: TrainBarTheme {
        let appearance = store.config.appearance
        return TrainBarTheme(
            configValue: appearance.theme,
            accentHex: appearance.accentHex,
            glassOpacity: appearance.glassOpacity
        )
    }
}
