import Foundation

public enum CoolingPreset: String, CaseIterable, Identifiable, Sendable {
    case quiet = "Quiet", balanced = "Balanced", performance = "Performance"
    public var id: Self { self }
    public static let startCelsius = 45.0
    public static let startPercent = 25.0

    public var fullSpeedCelsius: Double {
        switch self {
        case .quiet: 85
        case .balanced: 75
        case .performance: 65
        }
    }

    public var curve: PercentFanCurve {
        // Fixed, validated constants: only the slope changes between presets.
        try! PercentFanCurve(points: [.init(celsius: Self.startCelsius, percent: Self.startPercent),
                                     .init(celsius: fullSpeedCelsius, percent: 100)])
    }
}

/// Shared live/demo response. Input is max(CPU core average, GPU cluster average).
public struct LiveCurveResponse: Sendable {
    private var temperature: Double?
    private var percent = 0.0
    private var updatedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func step(curve: PercentFanCurve, celsius: Double?, at now: ContinuousClock.Instant) -> Double? {
        guard let celsius, (5...125).contains(celsius) else {
            self = Self()
            return nil
        }
        let seconds = updatedAt.map { min(5, max(0, Double($0.duration(to: now).components.seconds) +
            Double($0.duration(to: now).components.attoseconds) / 1e18)) } ?? 5
        if let previous = temperature, celsius < previous, previous - celsius < 2 {
            // Ignore small downward changes; upward changes take effect immediately.
        } else { temperature = celsius }
        let measured = temperature ?? celsius
        guard let target = curve.controlPercent(for: measured) else { return nil }
        percent = target >= percent ? target : max(target, percent - seconds * 10)
        updatedAt = now
        return percent
    }
}

extension Snapshot {
    public func curveTemperature(at now: ContinuousClock.Instant = .now) -> Double? {
        guard let cpu = zoneAverage(.cpu, at: now), let gpu = zoneAverage(.gpu, at: now) else { return nil }
        return max(cpu, gpu)
    }
}
