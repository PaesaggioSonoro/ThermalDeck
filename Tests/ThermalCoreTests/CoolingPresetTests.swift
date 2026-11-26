import Foundation
import Testing
import ThermalCore
@testable import HardwareAccess

@Test func presetsUseRequestedTemperatureRangesAndKeepPerformanceTheMostAggressive() {
    for (preset, start, full) in [(CoolingPreset.quiet, 70.0, 95.0), (.balanced, 65, 90), (.performance, 60, 85)] {
        var response = LiveCurveResponse()
        let now = ContinuousClock.now
        #expect(preset.startCelsius == start)
        #expect(preset.fullSpeedCelsius == full)
        #expect(response.step(curve: preset.curve, celsius: start - 0.1, at: now) == 0)
        #expect(response.step(curve: preset.curve, celsius: start, at: now) == 25)
        #expect(preset.curve.controlPercent(for: (start + full) / 2) == 62.5)
        #expect(preset.curve.controlPercent(for: full) == 100)
        #expect(preset.curve.points.count == 2)
    }
    for temperature in stride(from: 20.0, through: 115.0, by: 0.5) {
        let quiet = CoolingPreset.quiet.curve.controlPercent(for: temperature)!
        let balanced = CoolingPreset.balanced.curve.controlPercent(for: temperature)!
        let performance = CoolingPreset.performance.curve.controlPercent(for: temperature)!
        #expect(quiet <= balanced && balanced <= performance)
    }
}

@Test func curveResponseRisesImmediatelySmoothsDeclinesAndHonorsTheFinalPercentage() throws {
    let now = ContinuousClock.now
    let curve = try PercentFanCurve(points: [.init(celsius: 45, percent: 25), .init(celsius: 85, percent: 75)])
    #expect(curve.controlPercent(for: 30) == 0)
    #expect(curve.controlPercent(for: 90) == 75)
    #expect(curve.controlPercent(for: 100) == 75)
    #expect(curve.controlPercent(for: 125) == 75)
    var response = LiveCurveResponse()
    #expect(response.step(curve: curve, celsius: 45, at: now) == 25)
    #expect(response.step(curve: curve, celsius: 90, at: now + .seconds(1)) == 75)
    #expect(response.step(curve: curve, celsius: 50, at: now + .seconds(2)) == 65)
    #expect(response.step(curve: curve, celsius: nil, at: now + .seconds(3)) == nil)
    #expect(response.step(curve: curve, celsius: .nan, at: now + .seconds(4)) == nil)
}

@Test func curvePlotIncludesZeroBeforeActivationAndTheConstantTailThrough100Degrees() throws {
    let curve = try PercentFanCurve(points: [.init(celsius: 45, percent: 0), .init(celsius: 65, percent: 50),
                                            .init(celsius: 85, percent: 75)])
    let plotted = curve.controlPoints(in: 20...100)
    #expect(plotted.map(\.celsius) == [20, 45, 65, 85, 100])
    #expect(plotted.map(\.percent) == [0, 0, 50, 75, 75])
    #expect(curve.controlPoints(in: 90...100).map(\.percent) == [75, 75])
    #expect(curve.controlPoints(in: 20...40).map(\.percent) == [0, 0])
    let preset = CoolingPreset.balanced.curve
    #expect(preset.controlPoints(in: 20...100).filter { $0.celsius == 65 }.map(\.percent) == [0, 25])
    #expect(preset.points.count == 2)
}

@Test func helperControlTemperatureUsesBothCuratedAveragesAndNeverHotspotOrParkedValues() {
    var values: [String: Double] = ["Te05": 50, "Te0S": 60, "TCMz": 125]
    for key in ["Tg05", "Tg0S", "Tg0Y", "Tg0k", "Tg0z"] { values[key] = 47 }
    values["Tp1j"] = 40
    values["Tp01"] = 3.4
    #expect(M4ProTemperatureCatalog.controlTemperature { values[$0] } == 55)
    values["Tg05"] = 97
    #expect(M4ProTemperatureCatalog.controlTemperature { values[$0] } == 57)
    values["Tp01"] = 85
    #expect(M4ProTemperatureCatalog.controlTemperature { values[$0] } == 61)
    #expect(M4ProTemperatureCatalog.controlTemperature { $0.hasPrefix("Tg") ? nil : values[$0] } == nil)
    #expect(M4ProTemperatureCatalog.controlTemperature { $0.hasPrefix("Tg") ? values[$0] : nil } == nil)
}

@Test func curveTemperatureRequiresFreshCPUAndGPUAveragesAndIgnoresTheHotspot() {
    let now = ContinuousClock.now
    func average(_ id: SensorID, group: SensorGroup, value: Double?, age: Duration = .zero) -> Temperature {
        Temperature(id: id, group: group,
            reading: Reading(value, within: 5...125, at: .now, sampledAt: now - age, validity: .seconds(3)), format: "average")
    }
    let cpu = average(.cpuCoreAverage, group: .cpu, value: 52)
    let gpu = average(.gpuClusterAverage, group: .gpu, value: 61)
    let machine = Machine(model: "Fixture", chip: "Fixture", os: "Fixture")
    let snapshot = Snapshot(machine: machine, temperatures: [cpu, gpu],
        cpuHotspot: Reading(115, within: 5...125, at: .now), health: .live)
    #expect(snapshot.curveTemperature(at: now) == 61)
    let staleGPU = average(.gpuClusterAverage, group: .gpu, value: 61, age: .seconds(4))
    #expect(Snapshot(machine: machine, temperatures: [cpu, staleGPU], health: .partial).curveTemperature(at: now) == nil)
}
