import Testing
import ThermalCore
import Foundation
@testable import HardwareAccess

private final class FanRegisters: MaximumFanRegisters {
    var flag: Double = 0
    var modes: [Double] = [3, 3]
    var actual: [Double] = [0, 0]
    var targets: [Double] = [0, 0]
    let maxima: [Double] = [5_777, 5_600]
    var rejectSecondTarget = false
    var remainingModeRejections = 0
    var remainingIgnoredTargets = 0
    var refuseRelease = false
    var holdMeasuredSpeed = false
    var manualAvailableAt: ContinuousClock.Instant?
    var settleDelay: Duration?
    private var targetWrittenAt: [UInt8: ContinuousClock.Instant] = [:]
    var thermalPressure = false
    var curveTemperature: Double? = 75
    var writes = 0
    var time = ContinuousClock.now

    func read() -> MaximumFanReadback? {
        if let settleDelay {
            for (fan, writtenAt) in targetWrittenAt where writtenAt.duration(to: time) >= settleDelay {
                actual[Int(fan)] = targets[Int(fan)]
            }
        }
        return .init(override: flag, fans: modes.indices.map { index in
            .init(mode: modes[index], minimum: 1_350, maximum: maxima[index],
                  target: targets[index], actual: actual[index])
        })
    }

    func setOverride(_ enabled: Bool) -> Bool {
        writes += 1
        if !enabled && refuseRelease { return false }
        flag = enabled ? 1 : 0
        modes = enabled ? [0, 0] : [3, 3]
        if !enabled { targets = [0, 0] }
        return true
    }

    func setManual(_ enabled: Bool, fan: UInt8) -> Bool {
        writes += 1
        if enabled, let manualAvailableAt, time < manualAvailableAt {
            targets = [1_350, 1_458]
            actual = [1_350, 1_458]
            return false
        }
        if enabled && remainingModeRejections > 0 {
            remainingModeRejections -= 1
            return false
        }
        modes[Int(fan)] = enabled ? 1 : 0
        return true
    }

    func setMaximum(_ rpm: Double, fan: UInt8) -> Bool {
        writes += 1
        if fan == 1 && rejectSecondTarget { return false }
        if remainingIgnoredTargets > 0 {
            remainingIgnoredTargets -= 1
            return true
        }
        targets[Int(fan)] = rpm
        if settleDelay != nil {
            targetWrittenAt[fan] = time
        } else if !holdMeasuredSpeed {
            actual[Int(fan)] = rpm
        }
        return true
    }

    func setTarget(_ rpm: Double, fan: UInt8) -> Bool { setMaximum(rpm, fan: fan) }

    func controller() -> MaximumFanController {
        .init(registers: self, wait: { [self] delay in time += .seconds(delay) },
              now: { [self] in time }, temperature: { [self] in curveTemperature }, canOverride: { [self] in !thermalPressure })
    }
}

@Test func liveMaximumUsesBothLimitsAndConfirmsSystemModeOnRestore() {
    let registers = FanRegisters()
    let control = registers.controller()
    #expect(control.status() == .automatic)
    #expect(control.start() == .maximum)
    #expect(registers.targets == registers.maxima)
    #expect(control.restore() == .automatic)
    #expect(registers.flag == 0)
    #expect(registers.modes == [3, 3])
    #expect(!control.needsRestoration)
}

@Test func liveMaximumRejectsAnotherControllerWithoutWriting() {
    let registers = FanRegisters()
    registers.flag = 1
    registers.modes = [1, 1]
    let control = registers.controller()
    #expect(control.start() == .external)
    #expect(control.restore() == .external)
    #expect(registers.writes == 0)
}

@Test func liveMaximumRetriesRejectedModeWritesAndUnappliedTargets() {
    let registers = FanRegisters()
    registers.remainingModeRejections = 2
    registers.remainingIgnoredTargets = 2
    let control = registers.controller()
    #expect(control.start() == .maximum)
    #expect(registers.targets == registers.maxima)
    #expect(control.restore() == .automatic)
}

@Test func liveMaximumAllowsFirmwareSpinUpBeforeManualTargets() {
    let registers = FanRegisters()
    let began = registers.time
    registers.manualAvailableAt = began.advanced(by: .seconds(8))
    registers.settleDelay = .seconds(4)
    let control = registers.controller()
    #expect(control.start() == .maximum)
    #expect(began.duration(to: registers.time) >= .seconds(12))
    #expect(registers.actual == registers.maxima)
    #expect(control.restore() == .automatic)
}

@Test func liveMaximumRollsBackPartialWritesAndKeepsUnconfirmedOwnership() {
    let registers = FanRegisters()
    registers.rejectSecondTarget = true
    registers.refuseRelease = true
    let control = registers.controller()
    #expect(control.start() == .unconfirmed)
    #expect(control.needsRestoration)
    #expect(registers.modes == [0, 0])
    registers.refuseRelease = false
    #expect(control.restore() == .automatic)
    #expect(!control.needsRestoration)
}

@Test func liveMaximumRequiresMeasuredSpeedAndRollsBackIfTheFansDoNotSettle() {
    let registers = FanRegisters()
    registers.holdMeasuredSpeed = true
    let control = registers.controller()
    #expect(control.start() == .failed)
    #expect(registers.flag == 0)
    #expect(registers.modes == [3, 3])
}

@Test func liveMaximumHandsCoolingBackWhenThermalPressureRises() {
    let registers = FanRegisters()
    let control = registers.controller()
    #expect(control.start() == .maximum)
    registers.thermalPressure = true
    #expect(control.status() == .stopped)
    #expect(registers.flag == 0)
    #expect(registers.modes == [3, 3])
}

@Test func liveCurveArmsWithoutOverridingBelowItsStartAndRunsBothFansAtTheSamePercentage() {
    let registers = FanRegisters()
    registers.curveTemperature = 40
    let control = registers.controller()
    #expect(control.start(curve: CoolingPreset.balanced.curve) == .curve)
    #expect(registers.writes == 0)
    #expect(control.needsRestoration) // An armed curve still belongs to the requesting session.
    registers.curveTemperature = 75
    #expect(control.status() == .curve)
    let percent = CoolingPreset.balanced.curve.target(for: 75)!
    #expect(zip(registers.targets, registers.maxima).allSatisfy { abs($0 / $1 * 100 - percent) < 0.01 })
    registers.curveTemperature = 95
    #expect(control.status() == .curve)
    #expect(registers.targets == registers.maxima)
    #expect(control.restore() == .automatic)
    #expect(!control.needsRestoration)
}

@Test func liveCurveUpdatesAfterHandoffAndCanSwitchToMaximumAndBack() {
    let registers = FanRegisters()
    registers.manualAvailableAt = registers.time + .seconds(8)
    let control = MaximumFanController(registers: registers,
        wait: { registers.time += .seconds($0) }, now: { registers.time },
        temperature: { registers.time >= registers.manualAvailableAt! ? 100 : 75 })
    #expect(control.start(curve: CoolingPreset.quiet.curve) == .curve)
    #expect(registers.targets == registers.maxima)
    #expect(control.start() == .maximum)
    #expect(control.start(curve: CoolingPreset.performance.curve) == .curve)
    #expect(control.restore() == .automatic)
}

@Test func liveCurveReleasesToMacOSWhenCoolAndStaysArmedUntilExplicitAutomatic() {
    let registers = FanRegisters()
    let control = registers.controller()
    #expect(control.start(curve: CoolingPreset.quiet.curve) == .curve)
    registers.curveTemperature = 35
    registers.time += .seconds(5)
    #expect(control.status() == .curve)
    #expect(registers.flag == 0)
    #expect(registers.modes == [3, 3])
    #expect(control.needsRestoration)
    registers.curveTemperature = 80
    #expect(control.status() == .curve)
    #expect(registers.flag == 1)
    #expect(control.restore() == .automatic)
}

@Test func liveCurveMissingAveragesAndPartialWritesRestoreBothFans() {
    let registers = FanRegisters()
    let control = registers.controller()
    #expect(control.start(curve: CoolingPreset.quiet.curve) == .curve)
    registers.curveTemperature = nil
    #expect(control.status() == .failed)
    #expect(registers.flag == 0)
    #expect(!control.needsRestoration)
    registers.curveTemperature = 75
    registers.rejectSecondTarget = true
    #expect(control.start(curve: CoolingPreset.balanced.curve) == .failed)
    #expect(registers.modes == [3, 3])
    #expect(registers.flag == 0)
}

@Test func liveCurveRejectsStalledFansAndThermalPressure() {
    let registers = FanRegisters()
    registers.holdMeasuredSpeed = true
    let control = registers.controller()
    #expect(control.start(curve: CoolingPreset.performance.curve) == .curve)
    #expect(control.status() == .curve)
    registers.time += .seconds(13)
    #expect(control.status() == .failed)
    #expect(registers.flag == 0)
    registers.holdMeasuredSpeed = false
    #expect(control.start(curve: CoolingPreset.quiet.curve) == .curve)
    registers.thermalPressure = true
    #expect(control.status() == .failed)
    #expect(registers.flag == 0)
}

@Test func liveCustomCurveKeepsItsFinalPercentageAboveNinetyDegrees() throws {
    let registers = FanRegisters()
    let control = registers.controller()
    let curve = try PercentFanCurve(points: [.init(celsius: 45, percent: 25), .init(celsius: 85, percent: 75)])
    #expect(control.start(curve: curve) == .curve)
    for temperature in [85.0, 90, 95, 100] {
        registers.curveTemperature = temperature
        #expect(control.status() == .curve)
        #expect(zip(registers.targets, registers.maxima).allSatisfy { abs($0 - $1 * 0.75) <= 1 })
    }
    #expect(control.restore() == .automatic)
}
