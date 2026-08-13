import Foundation
import TrainBarCore

private final class EventCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ line: String) {
        lock.lock()
        lines.append(line)
        lock.unlock()
    }

    func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}

@main
struct SocketProbe {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            FileHandle.standardError.write(Data("usage: socket-probe SOCKET_PATH\n".utf8))
            Foundation.exit(2)
        }

        let completion = DispatchSemaphore(value: 0)
        let capture = EventCapture()
        let server = UnixDatagramServer(path: CommandLine.arguments[1])
        server.onMessage = { (data: Data) in
            guard let event = try? JSONDecoder().decode(MonitorEvent.self, from: data) else {
                return
            }
            let step = event.step.map { String($0) } ?? "nil"
            let metrics = event.metrics?.keys.sorted().joined(separator: ",") ?? ""
            capture.append("type=\(event.type) step=\(step) status=\(event.status ?? "nil") metrics=\(metrics)")
            if event.type == "finish" { completion.signal() }
        }
        try server.start()
        let result = completion.wait(timeout: .now() + 5)
        server.stop()
        capture.snapshot().forEach { print($0) }
        if result == .timedOut { Foundation.exit(1) }
    }
}
