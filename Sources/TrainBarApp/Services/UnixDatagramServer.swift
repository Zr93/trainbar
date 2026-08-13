import Darwin
import Foundation

final class UnixDatagramServer: @unchecked Sendable {
    enum ServerError: LocalizedError {
        case pathTooLong
        case socketCreation(Int32)
        case bind(Int32)

        var errorDescription: String? {
            switch self {
            case .pathTooLong: "TrainBar socket path is too long."
            case let .socketCreation(code): "Could not create TrainBar socket (errno \(code))."
            case let .bind(code): "Could not bind TrainBar socket (errno \(code))."
            }
        }
    }

    let path: String
    private let queue = DispatchQueue(label: "app.trainbar.socket", qos: .utility)
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceRead?
    var onMessage: (@Sendable (Data) -> Void)?

    init(path: String) {
        self.path = path
    }

    func start() throws {
        guard source == nil else { return }
        try FileManager.default.createDirectory(
            at: URL(fileURLWithPath: path).deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let descriptor = Darwin.socket(AF_UNIX, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { throw ServerError.socketCreation(errno) }
        fileDescriptor = descriptor
        _ = Darwin.fcntl(descriptor, F_SETFL, O_NONBLOCK)

        var address = sockaddr_un()
        let encodedPath = path.utf8CString
        let pathCapacity = MemoryLayout.size(ofValue: address.sun_path)
        guard encodedPath.count <= pathCapacity else {
            Darwin.close(descriptor)
            fileDescriptor = -1
            throw ServerError.pathTooLong
        }

        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: pathCapacity) { destination in
                for (index, byte) in encodedPath.enumerated() {
                    destination[index] = byte
                }
            }
        }

        Darwin.unlink(path)
        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.bind(
                    descriptor,
                    socketAddress,
                    socklen_t(MemoryLayout<sockaddr_un>.size)
                )
            }
        }
        guard bindResult == 0 else {
            let code = errno
            Darwin.close(descriptor)
            fileDescriptor = -1
            throw ServerError.bind(code)
        }
        Darwin.chmod(path, S_IRUSR | S_IWUSR)

        let readSource = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        readSource.setEventHandler { [weak self] in self?.drain() }
        readSource.setCancelHandler { Darwin.close(descriptor) }
        source = readSource
        readSource.resume()
    }

    func stop() {
        source?.cancel()
        source = nil
        fileDescriptor = -1
        Darwin.unlink(path)
    }

    deinit {
        stop()
    }

    private func drain() {
        guard fileDescriptor >= 0 else { return }
        while true {
            var bytes = [UInt8](repeating: 0, count: 65_536)
            let count = bytes.withUnsafeMutableBytes { buffer in
                Darwin.recv(fileDescriptor, buffer.baseAddress, buffer.count, 0)
            }
            if count > 0 {
                onMessage?(Data(bytes.prefix(count)))
            } else if count < 0, errno == EINTR {
                continue
            } else {
                break
            }
        }
    }
}
