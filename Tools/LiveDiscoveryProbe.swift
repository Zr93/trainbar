import Foundation
import TrainBarCore

/// Read-only diagnostic for the exact process discovery path used by TrainBar.
/// It never starts the socket, mutates config, or touches the archive.
@main
struct LiveDiscoveryProbe {
    static func main() throws {
        let configURL = CommandLine.arguments.dropFirst().first.map {
            URL(fileURLWithPath: ConfigFileStore.expandTilde($0))
        }
        let store = configURL.map(ConfigFileStore.init(url:)) ?? ConfigFileStore()
        let config = try store.loadOrCreate()
        let snapshots = try ProcessScanner().scan(config: config)
        let tensorBoard = TensorBoardEventReader()

        for run in snapshots {
            let children = run.childPIDs.map(String.init).joined(separator: ",")
            let events = run.logDirectory.map(tensorBoard.readNewScalars(logDirectory:)) ?? []
            let latestStep = events.map(\.step).max()
            let latestSPS = events
                .filter { $0.tag.lowercased().hasSuffix("/sps") || $0.tag.lowercased() == "sps" }
                .max { $0.step < $1.step }?.value
            let progress = latestStep.flatMap { step in
                run.total.map { Double(step) / $0 * 100 }
            }
            let fields: [String] = [
                "pid=\(run.pid)",
                "ppid=\(run.parentPID.map { String($0) } ?? "-")",
                "name=\(run.name)",
                "children=\(children)",
                "cpu=\(run.cpuPercent.map { String($0) } ?? "-")",
                "total=\(run.total.map { String($0) } ?? "-")",
                "current=\(latestStep.map { String($0) } ?? "-")",
                "progress=\(progress.map { String(format: "%.1f%%", $0) } ?? "-")",
                "sps=\(latestSPS.map { String(format: "%.1f", $0) } ?? "-")",
                "tb_events=\(events.count)",
                "script=\(run.script ?? "-")",
            ]
            print(fields.joined(separator: "\t"))
        }
        print("discovered=\(snapshots.count)")
    }
}
