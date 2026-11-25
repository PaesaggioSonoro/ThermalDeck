import Foundation
import Testing
import ThermalCore
@testable import HardwareAccess

@Test func parkedCoreRetainsItsLastMeasurementAcrossBankGapsAndResumesUpdating() throws {
    let now = ContinuousClock.now
    let date = Date()
    let id = SensorID(rawValue: "Tp1j")
    var cache = ParkedTemperatureReadings()
    func reading(_ primary: Double?, _ alternate: Double?, after seconds: Int) -> Reading {
        let value = M4ProTemperatureCatalog.Entry.activeValue(primary) ??
            M4ProTemperatureCatalog.Entry.activeValue(alternate)
        return Reading(value, within: 5...125, at: date.addingTimeInterval(Double(seconds)),
                       sampledAt: now + .seconds(seconds), validity: .seconds(2))
    }

    // Neither bank has reported a real measurement since launch.
    let parked = reading(40, 3.4, after: 0)
    #expect(cache.update(id, with: parked, at: now) == nil)

    let first = reading(40, 57.25, after: 1)
    #expect(cache.update(id, with: first, at: now + .seconds(1)) == nil)
    for second in [2, 5, 60] {
        let current = reading(40, 3.4, after: second)
        let fallback = cache.update(id, with: current, at: now + .seconds(second))
        let retained = try #require(fallback)
        #expect(retained.value == 57.25)
        #expect(retained.timestamp == first.timestamp)
        #expect(retained.expiresAt == first.expiresAt)
        #expect(current.freshValue(at: now + .seconds(second)) == nil)
    }

    // The primary bank wakes up; the next gap must hold the new value.
    let next = reading(62.5, 40, after: 61)
    #expect(cache.update(id, with: next, at: now + .seconds(61)) == nil)
    let missing = reading(nil, nil, after: 62)
    #expect(cache.update(id, with: missing, at: now + .seconds(62))?.value == 62.5)
    #expect(cache.update(id, with: missing, at: now + .seconds(62))?.timestamp == next.timestamp)
    #expect(cache.update(SensorID(rawValue: "Tp1n"), with: missing, at: now + .seconds(62)) == nil)

    // Resetting hardware after sleep starts with no previous-session values.
    cache = ParkedTemperatureReadings()
    #expect(cache.update(id, with: missing, at: now + .seconds(62)) == nil)
}

@Test func heldCoreValuesAreDisplayOnlyAndExpireWhenPollingStops() {
    let now = ContinuousClock.now
    let date = Date()
    let id = SensorID(rawValue: "Tp1j")
    let previous = Reading(75, within: 5...125, at: date.addingTimeInterval(-60),
                           sampledAt: now - .seconds(60), validity: .seconds(2))
    let current = Reading(nil, within: 5...125, at: date, sampledAt: now, validity: .seconds(2))
    let held = Temperature(id: id, label: "CPU Performance Core 1", group: .cpu, reading: current,
                           format: "flt ", lastKnownReading: previous)
    let fresh = Temperature(id: SensorID(rawValue: "Te05"), label: "CPU Efficiency Core 1", group: .cpu,
                            reading: Reading(45, within: 5...125, at: date, sampledAt: now), format: "flt ")
    let snapshot = Snapshot(machine: Machine(model: "Fixture", chip: "Fixture", os: "Fixture"),
                            temperatures: [fresh, held], health: .live)
    #expect(held.displayValue(at: now) == 75)
    #expect(held.displayReading(at: now)?.timestamp == previous.timestamp)
    #expect(held.reading.freshValue(at: now) == nil)
    #expect(snapshot.peak(.cpu, at: now) == 45)
    #expect(snapshot.zoneAverage(.cpu, at: now) == 45)
    #expect(MenuBarReadout.cpuHighest.value(in: snapshot, at: now) == 45)
    #expect(MenuBarReadout.highestTemperature.value(in: snapshot, at: now) == 45)
    #expect(MenuBarReadout.sensor(id).value(in: snapshot, at: now) == 75)
    #expect(HistoryRecord(snapshot: snapshot, selectedSensors: [id], now: now).values[.sensor(id)] == nil)

    var presentation = SensorPresentation()
    presentation.sort = .temperature
    #expect(presentation.sections(for: snapshot.temperatures, at: now).first?.sensors.first?.id == id)
    let expired = now + .seconds(2)
    #expect(held.displayValue(at: expired) == nil)
    #expect(MenuBarReadout.sensor(id).value(in: snapshot, at: expired) == nil)

    let initial = Temperature(id: id, group: .cpu, reading: current, format: "flt ")
    #expect(initial.displayValue(at: now) == nil)
    let derived = M4ProTemperatureCatalog.derivedTemperatures(from: snapshot.temperatures,
        at: date, started: now, validity: .seconds(2))
    #expect(derived.first { $0.id == .cpuCoreAverage }?.reading.freshValue(at: now) == 45)
}
