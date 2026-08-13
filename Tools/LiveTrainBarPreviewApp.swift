import AppKit
import SwiftUI
import TrainBarCore

/// Runs the production RunStore and menu UI against a caller-owned temporary
/// config/archive directory. This is used for live discovery QA without
/// touching the user's archive or competing for the production SDK socket.
@main
@MainActor
struct LiveTrainBarPreviewApplication: App {
    @StateObject private var store: RunStore

    init() {
        let rootPath = ProcessInfo.processInfo.environment["TRAINBAR_LIVE_QA_ROOT"]
            ?? "/tmp/trainbar-live-qa"
        let root = URL(fileURLWithPath: rootPath, isDirectory: true)
        _store = StateObject(
            wrappedValue: RunStore(
                configStore: ConfigFileStore(url: root.appendingPathComponent("config.json")),
                archiveStore: ArchiveStore(url: root.appendingPathComponent("archive.json"))
            )
        )
    }

    var body: some Scene {
        WindowGroup("TrainBar Live QA") {
            MenuPopoverView(
                primaryRuns: store.primaryRuns,
                observedRuns: store.observedRuns,
                archivedRuns: [],
                systemResources: store.systemResources,
                theme: theme,
                appearance: store.config.appearance,
                onQuit: { NSApp.terminate(nil) },
                onPinToPrimary: { run in store.pinToPrimary(run) },
                onUnpinFromPrimary: { run in store.unpinFromPrimary(run) }
            )
        }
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
