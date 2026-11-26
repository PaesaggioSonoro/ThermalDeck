import Charts
import SwiftUI
import ThermalCore

extension CoolingPreset {
    var profileColor: Color {
        switch self {
        case .quiet: .blue
        case .balanced: .teal
        case .performance: .orange
        }
    }
}

struct ProfileFanReading: Identifiable {
    let id: FanID
    let rpm: Double
    let percent: Double

    static func readings(in snapshot: Snapshot, at now: ContinuousClock.Instant = .now) -> [Self] {
        snapshot.fans.compactMap { fan in
            guard let rpm = fan.speed.freshValue(at: now), let maximum = fan.maximum,
                  maximum.isFinite, maximum > 0 else { return nil }
            return Self(id: fan.id, rpm: rpm, percent: rpm / maximum * 100)
        }
    }
}

struct ProfileTemperatureGuide: ChartContent {
    let celsius: Double
    let unit: TemperatureUnit
    let label: String
    let showLabel: Bool

    var plottedCelsius: Double { min(100, max(20, celsius)) }

    var body: some ChartContent {
        RuleMark(x: .value("Current temperature", unit.displayValue(plottedCelsius)))
            .foregroundStyle(Color(nsColor: .labelColor).opacity(0.6))
            .lineStyle(StrokeStyle(lineWidth: 1.5))
            .annotation(position: .top, alignment: .trailing,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                if showLabel {
                    Text("Now " + label + (celsius > 100 ? " →" : celsius < 20 ? " ←" : ""))
                        .font(.caption.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
                        .allowsHitTesting(false)
                }
            }
    }
}

struct ProfileLiveReadout: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 6) {
            LabeledContent("Current control temperature", value: model.temperature(model.snapshot.curveTemperature()))
            HStack(spacing: 16) {
                Label("Measured fans", systemImage: "diamond.fill")
                ForEach(ProfileFanReading.readings(in: model.snapshot)) { fan in
                    Text(fan.id.name + ": " + model.rpm(fan.rpm) + " · " +
                         fan.percent.formatted(.number.precision(.fractionLength(0...1))) + "%")
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
