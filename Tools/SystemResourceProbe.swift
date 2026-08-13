import Foundation
import TrainBarCore

@main
struct SystemResourceProbe {
    static func main() {
        let scanner = SystemResourceScanner()
        _ = scanner.scan() // establishes the CPU tick baseline
        Thread.sleep(forTimeInterval: 0.2)
        let sample = scanner.scan()

        for value in [sample.cpuPercent, sample.memoryPercent, sample.gpuPercent].compactMap({ $0 }) {
            precondition(value.isFinite && (0...100).contains(value))
        }
        if let temperature = sample.temperatureCelsius {
            precondition(temperature.isFinite && (0...130).contains(temperature))
        }
        precondition(sample.cpuPercent != nil)
        precondition(sample.memoryPercent != nil)
        precondition(sample.thermalState != nil)

        print(
            "system-resource-probe passed"
                + " cpu=\(format(sample.cpuPercent))"
                + " gpu=\(format(sample.gpuPercent))"
                + " memory=\(format(sample.memoryPercent))"
                + " temperature=\(sample.temperatureCelsius.map { String(format: "%.1fC", $0) } ?? "unavailable")"
                + " thermal=\(sample.thermalState?.rawValue ?? "unavailable")"
        )
    }

    private static func format(_ value: Double?) -> String {
        value.map { String(format: "%.1f%%", $0) } ?? "unavailable"
    }
}
