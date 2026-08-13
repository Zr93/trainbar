import Foundation
import TrainBarCore

@main
struct TensorBoardProbe {
    static func main() {
        guard CommandLine.arguments.count == 2 else {
            FileHandle.standardError.write(Data("usage: tensorboard-probe LOG_DIRECTORY\n".utf8))
            Foundation.exit(2)
        }
        let events = TensorBoardEventReader().readNewScalars(
            logDirectory: CommandLine.arguments[1]
        )
        let tags = Dictionary(grouping: events, by: \.tag)
        print("events=\(events.count) tags=\(tags.count)")
        for tag in tags.keys.sorted() {
            guard let values = tags[tag], let latest = values.max(by: { $0.step < $1.step }) else {
                continue
            }
            print("\(tag) count=\(values.count) last_step=\(latest.step) last_value=\(latest.value)")
        }
    }
}
