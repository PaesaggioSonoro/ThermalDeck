import Foundation
import Testing
import ThermalCore
@testable import ThermalDeck

@Test func profileChartUsesFreshMeasuredRPMRatherThanRequestedTargets() {
    let now = ContinuousClock.now
    func fan(_ id: Int, rpm: Double, maximum: Double?, age: Duration = .zero) -> Fan {
        Fan(id: .init(rawValue: id),
            speed: Reading(rpm, within: 0...20_000, at: .now, sampledAt: now - age, validity: .seconds(3)),
            minimum: 1_350, maximum: maximum, target: 4_500, mode: .manual)
    }
    let snapshot = Snapshot(machine: .init(model: "Fixture", chip: "Fixture", os: "Fixture"),
        fans: [fan(0, rpm: 2_000, maximum: 5_000), fan(1, rpm: 0, maximum: 6_000),
               fan(2, rpm: 3_000, maximum: 5_000, age: .seconds(10)), fan(3, rpm: 2_000, maximum: nil)], health: .live)
    let readings = ProfileFanReading.readings(in: snapshot, at: now)
    #expect(readings.map(\.id.rawValue) == [0, 1])
    #expect(readings.map(\.rpm) == [2_000, 0])
    #expect(readings.map(\.percent) == [40, 0])
}
