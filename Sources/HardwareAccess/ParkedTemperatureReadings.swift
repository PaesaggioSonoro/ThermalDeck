import ThermalCore

/// Session-only display fallback for probes whose firmware banks can both park.
struct ParkedTemperatureReadings {
    private var lastValid: [SensorID: Reading] = [:]

    mutating func update(_ id: SensorID, with reading: Reading, at now: ContinuousClock.Instant) -> Reading? {
        if reading.freshValue(at: now) != nil {
            lastValid[id] = reading
            return nil
        }
        return lastValid[id]
    }
}
