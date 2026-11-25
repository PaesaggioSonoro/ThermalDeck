import Foundation
import OSLog
import ThermalCore

struct MaximumFanReadback {
    let override: Double
    let fans: [Fan]

    struct Fan {
        let mode: Double
        let minimum: Double
        let maximum: Double
        let target: Double
        let actual: Double
    }

    var systemManaged: Bool { override == 0 && fans.count == 2 && fans.allSatisfy { $0.mode == 3 } }
}

protocol MaximumFanRegisters {
    func read() -> MaximumFanReadback?
    func setOverride(_ enabled: Bool) -> Bool
    func setManual(_ enabled: Bool, fan: UInt8) -> Bool
    func setMaximum(_ rpm: Double, fan: UInt8) -> Bool
    func setTarget(_ rpm: Double, fan: UInt8) -> Bool
}

extension SMCConnection: MaximumFanRegisters {
    func read() -> MaximumFanReadback? {
        guard number("FNum") == 2, let override = number("Ftst", formats: ["ui8 "]),
              [0, 1].contains(override) else { return nil }
        var fans: [MaximumFanReadback.Fan] = []
        for index in 0..<2 {
            let prefix = "F\(index)"
            guard let mode = number(prefix + "Md", formats: ["ui8 "]), [0, 1, 3].contains(mode),
                  let minimum = number(prefix + "Mn", formats: ["flt "]), (500...10_000).contains(minimum),
                  let maximum = number(prefix + "Mx", formats: ["flt "]), (1_000...10_000).contains(maximum),
                  minimum < maximum,
                  let target = number(prefix + "Tg", formats: ["flt "]), (0...20_000).contains(target),
                  let actual = number(prefix + "Ac", formats: ["flt "]), (0...20_000).contains(actual) else { return nil }
            fans.append(.init(mode: mode, minimum: minimum, maximum: maximum, target: target, actual: actual))
        }
        return .init(override: override, fans: fans)
    }

    func setOverride(_ enabled: Bool) -> Bool { setFanOverride(enabled) }
    func setManual(_ enabled: Bool, fan: UInt8) -> Bool { setFanManual(enabled, fan: fan) }
    func setMaximum(_ rpm: Double, fan: UInt8) -> Bool { setFanMaximum(rpm, fan: fan) }
    func setTarget(_ rpm: Double, fan: UInt8) -> Bool { setFanTarget(rpm, fan: fan) }
}

/// Access this controller from one serial queue. No controller state is persisted.
public final class MaximumFanController {
    private static let log = Logger(subsystem: "org.thermaldeck.local", category: "fan-control")
    private let registers: any MaximumFanRegisters
    private let wait: (TimeInterval) -> Void
    private let now: () -> ContinuousClock.Instant
    private let canOverride: () -> Bool
    private let temperature: () -> Double?
    private var activeCurve: PercentFanCurve?
    private var response = LiveCurveResponse()
    private var divergedSince: ContinuousClock.Instant?
    private var bounds: [ClosedRange<Double>] = []
    private var ownsOverride = false
    private var touchedFans: Set<UInt8> = []
    private var expected: [Double] = []

    public static func supports(_ machine: Machine) -> Bool {
        machine.model == "Mac16,7" && machine.chip == "Apple M4 Pro" &&
            machine.os == "macOS 26.6.2 (25G83)"
    }

    public convenience init?() {
        guard MaximumFanController.supports(AppleSMCSource().machine),
              let connection = try? SMCConnection() else { return nil }
        self.init(registers: connection, temperature: {
            M4ProTemperatureCatalog.controlTemperature { connection.number($0, formats: ["flt ", "sp78", "ioft"]) }
        }, canOverride: {
            let thermalState = ProcessInfo.processInfo.thermalState
            return thermalState == .nominal || thermalState == .fair
        })
    }

    init(registers: any MaximumFanRegisters, wait: @escaping (TimeInterval) -> Void = Thread.sleep,
         now: @escaping () -> ContinuousClock.Instant = { .now },
         temperature: @escaping () -> Double? = { nil },
         canOverride: @escaping () -> Bool = { true }) {
        self.registers = registers
        self.wait = wait
        self.now = now
        self.canOverride = canOverride
        self.temperature = temperature
    }

    public var needsRestoration: Bool { activeCurve != nil || ownsOverride || !touchedFans.isEmpty }

    public func status() -> FanControlResult {
        if activeCurve != nil { return updateCurve() }
        if needsRestoration {
            if canOverride() && atMaximum(registers.read()) { return .maximum }
            return restore() == .automatic ? .stopped : .unconfirmed
        }
        guard let reading = registers.read() else { return .unavailable }
        return reading.systemManaged ? .automatic : .external
    }

    public func start() -> FanControlResult {
        if activeCurve == nil && needsRestoration { return status() }
        activeCurve = nil
        guard canOverride() else { return needsRestoration ? failedStart("Thermal pressure") : .thermalPressure }
        guard let baseline = registers.read() else { return needsRestoration ? failedStart("Missing readback") : .unavailable }
        if !needsRestoration {
            guard baseline.systemManaged else { return .external }
            bounds = baseline.fans.map { $0.minimum...$0.maximum }
            guard acquire() else { return failedStart("Firmware did not yield both fans") }
        }
        let targets = baseline.fans.map(\.maximum)
        guard configureTargets({ targets }, maximum: true) else {
            return failedStart("Could not confirm both manual fan targets")
        }
        expected = targets
        guard poll(for: .seconds(12), while: canOverride, until: { atMaximum($0) }) else {
            logReadback("Fan speed did not settle")
            return failedStart("Both fans did not reach maximum speed")
        }
        return .maximum
    }

    public func start(curve: PercentFanCurve) -> FanControlResult {
        guard canOverride() else { return needsRestoration ? failedStart("Thermal pressure") : .thermalPressure }
        guard let baseline = registers.read() else { return .unavailable }
        guard ownsOverride || baseline.systemManaged else { return .external }
        if !ownsOverride { bounds = baseline.fans.map { $0.minimum...$0.maximum } }
        activeCurve = curve
        response = LiveCurveResponse()
        divergedSince = nil
        return updateCurve()
    }

    private func acquire() -> Bool {
        ownsOverride = true
        return registers.setOverride(true) && poll(for: .seconds(7), while: canOverride, until: {
            $0.override == 1 && $0.fans.count == 2 && $0.fans.allSatisfy { $0.mode == 0 }
        })
    }

    private func updateCurve() -> FanControlResult {
        guard let curve = activeCurve, canOverride(), let reading = registers.read(),
              reading.fans.map({ $0.minimum...$0.maximum }) == bounds,
              let percent = response.step(curve: curve, celsius: temperature(), at: now()) else {
            return failedStart("Curve temperature or fan capabilities unavailable")
        }
        if ownsOverride {
            guard targetsApplied(reading, targets: expected) else { return failedStart("Curve readback diverged") }
            let deviated = zip(reading.fans, expected).contains { abs($0.actual - $1) > max(300, $1 * 0.25) }
            if deviated {
                divergedSince = divergedSince ?? now()
                if let since = divergedSince, since.duration(to: now()) >= .seconds(12) {
                    return failedStart("Curve fan speed did not settle")
                }
            } else { divergedSince = nil }
        } else if !reading.systemManaged { return failedStart("Another controller acquired the fans") }

        if percent <= 0 {
            if ownsOverride {
                let savedResponse = response
                guard restore() == .automatic else { return .unconfirmed }
                activeCurve = curve
                response = savedResponse
                bounds = reading.fans.map { $0.minimum...$0.maximum }
            }
            return .curve
        }
        if !ownsOverride {
            guard acquire() else { return failedStart("Firmware did not yield both fans") }
        }
        // Re-read the averages throughout the handoff: firmware can take seconds
        // to yield, so the temperature from before spin-up must not set the target.
        guard configureTargets({ [self] in
            guard let percent = response.step(curve: curve, celsius: temperature(), at: now()) else { return nil }
            return bounds.map { max($0.lowerBound, $0.upperBound * percent / 100) }
        }, maximum: false) else { return failedStart("Curve targets could not be verified") }
        return .curve
    }

    public func restore() -> FanControlResult {
        activeCurve = nil
        response = LiveCurveResponse()
        divergedSince = nil
        guard ownsOverride || !touchedFans.isEmpty else {
            guard let reading = registers.read() else { return .unavailable }
            return reading.systemManaged ? .automatic : .external
        }
        expected = []
        if registers.read()?.systemManaged == true {
            clearOwnership()
            return .automatic
        }
        // Restore each fan this session touched, then release the global flag it acquired.
        for id in touchedFans.sorted() {
            guard let current = registers.read(), current.override == 1,
                  current.fans.dropFirst(Int(id)).first?.mode == 1 else { continue }
            _ = registers.setManual(false, fan: id)
        }
        if ownsOverride, registers.read()?.override != 0 { _ = registers.setOverride(false) }
        guard poll(for: .seconds(8), until: { $0.systemManaged }) else { return .unconfirmed }
        clearOwnership()
        return .automatic
    }

    private func configureTargets(_ targets: () -> [Double]?, maximum: Bool) -> Bool {
        let deadline = now().advanced(by: .seconds(18))
        var pendingTargets: [Double]?
        repeat {
            guard canOverride(), let reading = registers.read(), reading.override == 1,
                  reading.fans.map({ $0.minimum...$0.maximum }) == bounds,
                  let latest = targets(), latest.count == 2,
                  zip(bounds, latest).allSatisfy({ $0.contains($1) }),
                  reading.fans.allSatisfy({ $0.mode == 0 || $0.mode == 1 }) else { return false }
            // Freeze decreases during one write/readback transaction, but honor
            // rising demand immediately. A moving target must not cause a timeout.
            let requested = pendingTargets.map { previous in zip(previous, latest).map { max($0, $1) } } ?? latest
            if reading.fans.allSatisfy({ $0.mode == 1 }) { pendingTargets = requested }
            if targetsApplied(reading, targets: requested) {
                expected = requested
                return true
            }
            for (index, fan) in reading.fans.enumerated() {
                let id = UInt8(index)
                if fan.mode == 0 {
                    touchedFans.insert(id)
                    _ = registers.setManual(true, fan: id)
                } else if touchedFans.contains(id), abs(fan.target - requested[index]) > 1 {
                    if maximum { _ = registers.setMaximum(requested[index], fan: id) }
                    else { _ = registers.setTarget(requested[index], fan: id) }
                }
            }
            wait(0.15)
        } while now() < deadline
        logReadback("Manual fan targets did not settle")
        return false
    }

    private func logReadback(_ reason: String) {
        guard let reading = registers.read() else { return }
        for (index, fan) in reading.fans.enumerated() {
            Self.log.error("\(reason, privacy: .public), fan \(index + 1), mode: \(fan.mode), target: \(fan.target), measured: \(fan.actual) RPM")
        }
    }

    private func failedStart(_ reason: String) -> FanControlResult {
        Self.log.error("\(reason, privacy: .public)")
        return restore() == .automatic ? .failed : .unconfirmed
    }

    private func clearOwnership() {
        expected = []
        bounds = []
        touchedFans.removeAll()
        ownsOverride = false
    }

    private func atMaximum(_ reading: MaximumFanReadback?) -> Bool {
        guard let reading, targetsApplied(reading, targets: expected) else { return false }
        return zip(reading.fans, expected).allSatisfy { fan, rpm in
            abs(fan.actual - rpm) <= 250
        }
    }

    private func targetsApplied(_ reading: MaximumFanReadback, targets: [Double]) -> Bool {
        guard reading.override == 1, targets.count == 2, reading.fans.count == targets.count,
              reading.fans.map({ $0.minimum...$0.maximum }) == bounds,
              touchedFans.count == targets.count else { return false }
        return zip(reading.fans, targets).allSatisfy { fan, rpm in
            fan.mode == 1 && (fan.minimum...fan.maximum).contains(rpm) && abs(fan.target - rpm) <= 1
        }
    }

    private func poll(for duration: Duration, while allowed: () -> Bool = { true },
                      until matches: (MaximumFanReadback) -> Bool) -> Bool {
        let deadline = now().advanced(by: duration)
        repeat {
            guard allowed() else { return false }
            if let reading = registers.read(), matches(reading) { return true }
            wait(0.15)
        } while now() < deadline
        return false
    }
}
