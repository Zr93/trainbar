import Foundation

public struct TensorBoardScalarEvent: Hashable, Sendable {
    public let timestamp: Date
    public let step: Int64
    public let tag: String
    public let value: Double
}

public final class TensorBoardEventReader: @unchecked Sendable {
    private let lock = NSLock()
    private var offsets: [String: UInt64] = [:]

    public init() {}

    public func readNewScalars(logDirectory: String) -> [TensorBoardScalarEvent] {
        let directory = URL(fileURLWithPath: logDirectory, isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        let files = enumerator.compactMap { item -> URL? in
            guard let url = item as? URL,
                  url.lastPathComponent.hasPrefix("events.out.tfevents.")
            else { return nil }
            return url
        }
        return files.flatMap(readNewScalars(file:)).sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
            return $0.step < $1.step
        }
    }

    private func readNewScalars(file: URL) -> [TensorBoardScalarEvent] {
        let path = file.path
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        let fileSize = (attributes?[.size] as? NSNumber)?.uint64Value ?? 0

        lock.lock()
        var offset = offsets[path, default: 0]
        if fileSize < offset { offset = 0 }
        lock.unlock()

        guard let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: offset)
        } catch {
            return []
        }
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return [] }

        let parsed = Self.parseTFRecords(data)
        lock.lock()
        offsets[path] = offset + UInt64(parsed.consumedBytes)
        lock.unlock()
        return parsed.events
    }

    static func parseTFRecords(
        _ data: Data
    ) -> (events: [TensorBoardScalarEvent], consumedBytes: Int) {
        let bytes = [UInt8](data)
        var index = 0
        var events: [TensorBoardScalarEvent] = []

        while index + 12 <= bytes.count {
            let recordStart = index
            let length = littleEndianUInt64(bytes, at: index)
            index += 8
            index += 4 // masked CRC for the encoded length
            guard length <= 64 * 1_024 * 1_024 else { break }
            let payloadLength = Int(length)
            guard index + payloadLength + 4 <= bytes.count else {
                index = recordStart
                break
            }
            let payload = Data(bytes[index..<(index + payloadLength)])
            index += payloadLength
            index += 4 // masked CRC for the payload
            events.append(contentsOf: parseEvent(payload))
        }
        return (events, index)
    }

    private static func parseEvent(_ data: Data) -> [TensorBoardScalarEvent] {
        var cursor = ProtobufCursor(data)
        var wallTime = Date()
        var step: Int64 = 0
        var summaries: [Data] = []

        while let field = cursor.nextField() {
            switch (field.number, field.wireType) {
            case (1, 1):
                if let bits = cursor.readFixed64() {
                    wallTime = Date(timeIntervalSince1970: Double(bitPattern: bits))
                }
            case (2, 0):
                if let value = cursor.readVarint() { step = Int64(bitPattern: value) }
            case (5, 2):
                if let value = cursor.readBytes() { summaries.append(value) }
            default:
                guard cursor.skip(wireType: field.wireType) else { return [] }
            }
        }

        return summaries.flatMap { summary in
            parseSummary(summary).map { tag, value in
                TensorBoardScalarEvent(
                    timestamp: wallTime,
                    step: step,
                    tag: tag,
                    value: value
                )
            }
        }
    }

    private static func parseSummary(_ data: Data) -> [(String, Double)] {
        var cursor = ProtobufCursor(data)
        var values: [(String, Double)] = []
        while let field = cursor.nextField() {
            if field.number == 1, field.wireType == 2, let bytes = cursor.readBytes() {
                if let scalar = parseSummaryValue(bytes) { values.append(scalar) }
            } else if !cursor.skip(wireType: field.wireType) {
                break
            }
        }
        return values
    }

    private static func parseSummaryValue(_ data: Data) -> (String, Double)? {
        var cursor = ProtobufCursor(data)
        var tag: String?
        var value: Double?
        while let field = cursor.nextField() {
            switch (field.number, field.wireType) {
            case (1, 2):
                if let bytes = cursor.readBytes() {
                    tag = String(data: bytes, encoding: .utf8)
                }
            case (2, 5):
                if let bits = cursor.readFixed32() {
                    value = Double(Float(bitPattern: bits))
                }
            case (8, 2):
                if let tensor = cursor.readBytes(), let scalar = parseTensor(tensor) {
                    value = scalar
                }
            default:
                guard cursor.skip(wireType: field.wireType) else { return nil }
            }
        }
        guard let tag, let value, value.isFinite else { return nil }
        return (tag, value)
    }

    private static func parseTensor(_ data: Data) -> Double? {
        var cursor = ProtobufCursor(data)
        var dtype: UInt64?
        var content: Data?
        var floatValue: Float?
        var doubleValue: Double?
        var integerValue: UInt64?
        while let field = cursor.nextField() {
            switch (field.number, field.wireType) {
            case (1, 0): dtype = cursor.readVarint()
            case (4, 2): content = cursor.readBytes()
            case (5, 5):
                if let bits = cursor.readFixed32() { floatValue = Float(bitPattern: bits) }
            case (6, 1):
                if let bits = cursor.readFixed64() { doubleValue = Double(bitPattern: bits) }
            case (7, 0): integerValue = cursor.readVarint()
            default:
                guard cursor.skip(wireType: field.wireType) else { return nil }
            }
        }
        if let content {
            let bytes = [UInt8](content)
            switch dtype {
            case 1 where bytes.count >= 4:
                return Double(Float(bitPattern: littleEndianUInt32(bytes, at: 0)))
            case 2 where bytes.count >= 8:
                return Double(bitPattern: littleEndianUInt64(bytes, at: 0))
            case 3 where bytes.count >= 4,
                 9 where bytes.count >= 4:
                return Double(Int32(bitPattern: littleEndianUInt32(bytes, at: 0)))
            case 10 where bytes.count >= 8:
                return Double(Int64(bitPattern: littleEndianUInt64(bytes, at: 0)))
            default: break
            }
        }
        if let doubleValue { return doubleValue }
        if let floatValue { return Double(floatValue) }
        if let integerValue { return Double(integerValue) }
        return nil
    }

    private static func littleEndianUInt32(_ bytes: [UInt8], at index: Int) -> UInt32 {
        UInt32(bytes[index])
            | UInt32(bytes[index + 1]) << 8
            | UInt32(bytes[index + 2]) << 16
            | UInt32(bytes[index + 3]) << 24
    }

    private static func littleEndianUInt64(_ bytes: [UInt8], at index: Int) -> UInt64 {
        UInt64(littleEndianUInt32(bytes, at: index))
            | UInt64(littleEndianUInt32(bytes, at: index + 4)) << 32
    }
}

private struct ProtobufCursor {
    private let bytes: [UInt8]
    private(set) var index = 0

    init(_ data: Data) {
        bytes = [UInt8](data)
    }

    mutating func nextField() -> (number: Int, wireType: Int)? {
        guard index < bytes.count, let key = readVarint() else { return nil }
        return (Int(key >> 3), Int(key & 0x07))
    }

    mutating func readVarint() -> UInt64? {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count, shift < 64 {
            let byte = bytes[index]
            index += 1
            value |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        return nil
    }

    mutating func readFixed32() -> UInt32? {
        guard index + 4 <= bytes.count else { return nil }
        let value = UInt32(bytes[index])
            | UInt32(bytes[index + 1]) << 8
            | UInt32(bytes[index + 2]) << 16
            | UInt32(bytes[index + 3]) << 24
        index += 4
        return value
    }

    mutating func readFixed64() -> UInt64? {
        guard let low = readFixed32(), let high = readFixed32() else { return nil }
        return UInt64(low) | UInt64(high) << 32
    }

    mutating func readBytes() -> Data? {
        guard let length = readVarint(), length <= UInt64(Int.max) else { return nil }
        let count = Int(length)
        guard index + count <= bytes.count else { return nil }
        let data = Data(bytes[index..<(index + count)])
        index += count
        return data
    }

    mutating func skip(wireType: Int) -> Bool {
        switch wireType {
        case 0: return readVarint() != nil
        case 1:
            guard index + 8 <= bytes.count else { return false }
            index += 8
            return true
        case 2: return readBytes() != nil
        case 5:
            guard index + 4 <= bytes.count else { return false }
            index += 4
            return true
        default: return false
        }
    }
}
