import Foundation
import TrainBarCore

@main
struct ProcessScannerProbe {
    static func main() throws {
        let runs = try ProcessScanner().scan(config: .default)
        for run in runs {
            print(
                "pid=\(run.pid) name=\(run.name) total=\(run.total.map { String($0) } ?? "nil") "
                    + "unit=\(run.unit) log=\(run.logDirectory ?? "nil")"
            )
        }
    }
}
