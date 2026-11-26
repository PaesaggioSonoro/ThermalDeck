import Charts
import SwiftUI
import ThermalCore

struct ProfilesView: View {
    let model: AppModel
    @State private var editing = false
    @State private var hoveredPresetX: Double?

    var body: some View {
        GroupBox("Cooling profiles") {
            HStack {
                row("Automatic", active: model.coolingLabel == "Automatic",
                    detail: "Leave cooling to the system.", icon: "fan",
                    color: model.coolingLabel == "Automatic" ? .teal : .secondary)
                if model.canUseAutomaticCooling {
                    Button("Use Automatic", action: model.useAutomaticCooling)
                }
            }
            Divider()
            Text("Each profile starts at 25% speed and ramps linearly to 100%.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(CoolingPreset.allCases) { preset in
                HStack {
                    row(preset.rawValue, active: model.coolingLabel == preset.rawValue,
                        detail: "Starts at \(model.temperature(preset.startCelsius)); full speed at \(model.temperature(preset.fullSpeedCelsius)).",
                        icon: "fan", color: preset.profileColor)
                    Button("Use \(preset.rawValue)") { model.activateCurve(preset.curve, name: preset.rawValue) }
                        .disabled(!model.canSelectCurve)
                }
                Divider()
            }
            presetChart
            ProfileLiveReadout(model: model)
            Text("Uses the higher of CPU Core Average and GPU Cluster Average. Both fans follow the same percentage; Performance starts cooling first.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            HStack(alignment: .center) {
                row("Custom", active: model.coolingLabel == "Custom",
                    detail: "Choose your own shared percentage curve.", icon: "chart.xyaxis.line", color: .teal)
                Button("Use Saved Curve", action: model.activateDemoCurve)
                    .disabled(model.preferences.storedPercentCurve == nil || !model.canSelectCurve)
                Button(editing ? "Hide Editor" : "Edit Curve…") { editing.toggle() }
            }
            if let live = model.liveCooling, let message = live.availability.message {
                HStack {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                    if let title = live.availability.setupTitle {
                        Button(title, action: live.setUp).disabled(live.preparingInstaller || live.needsRestoration)
                    }
                }
            }
            if let notice = model.demoCooling?.notice ?? model.liveCooling?.notice {
                Text(notice).font(.caption).foregroundStyle(.secondary)
            }
        }
        if editing { CurveEditor(model: model) }
    }

    private var presetChart: some View {
        let unit = model.preferences.unit
        let palette = CoolingPreset.allCases.map(\.profileColor)
        let current = model.snapshot.curveTemperature()
        let measured = ProfileFanReading.readings(in: model.snapshot)
        return Chart {
            ForEach(CoolingPreset.allCases) { preset in
                let points = preset.curve.controlPoints(in: 20...100)
                ForEach(points.indices, id: \.self) { index in
                    let point = points[index]
                    LineMark(x: .value("Temperature", unit.displayValue(point.celsius)),
                             y: .value("Fan speed", point.percent))
                        .foregroundStyle(by: .value("Profile", preset.rawValue))
                }
                ForEach(preset.curve.points.indices, id: \.self) { index in
                    let point = preset.curve.points[index]
                    PointMark(x: .value("Temperature", unit.displayValue(point.celsius)),
                              y: .value("Fan speed", point.percent))
                        .foregroundStyle(by: .value("Profile", preset.rawValue))
                }
            }
            if let current {
                let displayed = unit.displayValue(min(100, max(20, current)))
                ProfileTemperatureGuide(celsius: current, unit: unit, label: model.temperature(current),
                                        showLabel: hoveredPresetX == nil)
                ForEach(CoolingPreset.allCases) { preset in
                    if let percent = preset.curve.controlPercent(for: current) {
                        PointMark(x: .value("Current temperature", displayed), y: .value("Fan speed", percent))
                            .foregroundStyle(preset.profileColor)
                            .symbolSize(model.coolingLabel == preset.rawValue ? 85 : 40)
                    }
                }
                ForEach(measured) { fan in
                    PointMark(x: .value("Current temperature", displayed), y: .value("Measured fan speed", min(100, fan.percent)))
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .symbol(.diamond)
                        .symbolSize(45)
                }
            }
            if let hoveredPresetX {
                let celsius = unit.celsiusValue(hoveredPresetX)
                RuleMark(x: .value("Temperature", hoveredPresetX))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        ChartInspection(title: model.temperature(celsius), rows: CoolingPreset.allCases.enumerated().map { index, preset in
                            .init(label: preset.rawValue,
                                  value: (preset.curve.controlPercent(for: celsius) ?? 0).formatted(.number.precision(.fractionLength(0...1))) + "%",
                                  color: palette[index])
                        })
                    }
            }
        }
        .chartYScale(domain: 0...100)
        .curveTemperatureAxis(unit)
        .chartForegroundStyleScale(domain: CoolingPreset.allCases.map(\.rawValue), range: palette)
        .chartXAxisLabel(unit.symbol)
        .chartYAxisLabel("%")
        .chartPointerSelection($hoveredPresetX)
        .onChange(of: unit) { hoveredPresetX = nil }
        .frame(height: 260)
        .padding(.vertical, 8)
    }

    private func row(_ title: String, active: Bool, detail: String, icon: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: active ? "checkmark.circle.fill" : icon)
                .foregroundStyle(color)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.body.weight(.medium))
                    if active { Text("Active").font(.caption).foregroundStyle(.secondary) }
                }
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }
}

private struct CurveEditor: View {
    let model: AppModel
    private struct DraftPoint: Identifiable {
        let id = UUID()
        var value: PercentCurvePoint
    }

    @State private var draft: [DraftPoint]
    @State private var selectedX: Double?
    @State private var hoveredX: Double?
    @State private var previewCelsius = 65.0
    private let legacyNotice: String?

    init(model: AppModel) {
        self.model = model
        let saved = model.preferences.storedPercentCurve
        let legacy = model.preferences.storedCurve
        let converted = legacy.flatMap {
            PercentFanCurve(converting: $0, fanMaxima: model.snapshot.fans.map(\.maximum))
        }
        if saved == nil, legacy != nil {
            legacyNotice = converted == nil ?
                "The earlier RPM draft is preserved. Conversion requires two matching fan maximums and speeds within that range." :
                "The earlier RPM draft was converted using the two matching fan maximums. Save to keep the percentage draft."
        } else {
            legacyNotice = nil
        }
        let initial = (saved ?? converted)?.points ?? [
            .init(celsius: 45, percent: model.demoCooling == nil ? 30 : 50),
            .init(celsius: 65, percent: model.demoCooling == nil ? 50 : 65),
            .init(celsius: 85, percent: 85)
        ]
        _draft = State(initialValue: initial.map { DraftPoint(value: $0) })
    }

    var body: some View {
        let unit = model.preferences.unit
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        let curve = try? PercentFanCurve(points: points)
        let inspectedCelsius = hoveredX.map(unit.celsiusValue) ?? previewCelsius
        let current = model.snapshot.curveTemperature()
        let measured = ProfileFanReading.readings(in: model.snapshot)
        GroupBox("Shared fan curve") {
            Text("Both fans use this percentage of their reported maximum. Below the first temperature, or at 0%, macOS controls cooling. Positive targets respect each fan’s minimum. Beyond the last point, the requested percentage stays constant.")
                .font(.callout).foregroundStyle(.secondary)
            if let legacyNotice {
                Text(legacyNotice).font(.callout).foregroundStyle(.secondary)
            }
            Chart {
                if let curve {
                    let plotted = curve.controlPoints(in: 20...100)
                    ForEach(plotted.indices, id: \.self) { index in
                        let point = plotted[index]
                        LineMark(x: .value("Temperature", unit.displayValue(point.celsius)), y: .value("Fan speed (%)", point.percent))
                            .foregroundStyle(.teal)
                    }
                    ForEach(curve.points.indices, id: \.self) { index in
                        let point = curve.points[index]
                        if (20...100).contains(point.celsius) {
                            PointMark(x: .value("Temperature", unit.displayValue(point.celsius)), y: .value("Fan speed (%)", point.percent))
                                .foregroundStyle(.teal)
                        }
                    }
                    if let current {
                        let displayed = unit.displayValue(min(100, max(20, current)))
                        ProfileTemperatureGuide(celsius: current, unit: unit, label: model.temperature(current),
                                                showLabel: hoveredX == nil)
                        if let percent = curve.controlPercent(for: current) {
                            PointMark(x: .value("Current temperature", displayed), y: .value("Fan speed", percent))
                                .foregroundStyle(.teal)
                                .symbolSize(75)
                        }
                        ForEach(measured) { fan in
                            PointMark(x: .value("Current temperature", displayed), y: .value("Measured fan speed", min(100, fan.percent)))
                                .foregroundStyle(Color(nsColor: .labelColor))
                                .symbol(.diamond)
                                .symbolSize(45)
                        }
                    }
                    if let percent = curve.controlPercent(for: inspectedCelsius) {
                        if hoveredX != nil {
                            RuleMark(x: .value("Temperature", unit.displayValue(inspectedCelsius)))
                                .foregroundStyle(.secondary)
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .annotation(position: .top, alignment: .leading,
                                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                    ChartInspection(title: model.temperature(inspectedCelsius), rows: [
                                        .init(label: "Fan speed", value: percent.formatted(format) + "%", color: .teal)
                                    ])
                                }
                        }
                        PointMark(x: .value("Temperature", unit.displayValue(inspectedCelsius)), y: .value("Fan speed (%)", percent))
                            .foregroundStyle(.orange)
                            .symbolSize(65)
                    }
                }
            }
            .curveTemperatureAxis(unit)
            .chartYScale(domain: 0.0...100.0)
            .chartXAxisLabel(unit.symbol)
            .chartYAxisLabel("%")
            .frame(height: 300)
            .chartPointerSelection($hoveredX, onSelect: { selectedX = $0 })
            .onChange(of: unit) { hoveredX = nil; selectedX = nil }
            .onChange(of: selectedX) {
                if let selectedX { previewCelsius = min(100, max(20, unit.celsiusValue(selectedX))) }
            }
            ProfileLiveReadout(model: model)
            Slider(value: $previewCelsius, in: 20...100, step: 1) {
                Text("Simulated temperature")
            }
            LabeledContent(model.temperature(previewCelsius), value: curve?.controlPercent(for: previewCelsius).map { $0.formatted(format) + "%" } ?? "—")
                .monospacedDigit()
            Divider().padding(.vertical, 5)
            ForEach(Array(draft.enumerated()), id: \.element.id) { index, entry in
                let temperature = field(entry, \.celsius)
                let displayed = Binding(get: { unit.displayValue(temperature.wrappedValue) },
                                        set: { temperature.wrappedValue = unit.celsiusValue($0) })
                HStack {
                    Text("Point \(index + 1)").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    TextField("Temperature for point \(index + 1)", value: displayed, format: format)
                        .labelsHidden().frame(width: 76)
                    Text(unit.symbol).frame(width: 24, alignment: .leading)
                    TextField("Fan speed percent for point \(index + 1)", value: field(entry, \.percent), format: format)
                        .labelsHidden().frame(width: 84)
                    Text("%")
                    Button { draft.removeAll { $0.id == entry.id } } label: {
                        Image(systemName: "minus.circle").accessibilityLabel("Remove point \(index + 1)")
                    }
                    .buttonStyle(.borderless).disabled(points.count <= 2)
                }
            }
            if let validationMessage {
                Label(validationMessage, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
            HStack {
                Button("Add Point") {
                    guard let last = points.last else { return }
                    draft.append(DraftPoint(value: .init(celsius: min(100, last.celsius + 5), percent: last.percent)))
                }
                .disabled(points.count >= 12 || (points.last?.celsius ?? 100) >= 100)
                Spacer()
                Button("Save Curve") {
                    if let curve { model.preferences.storedPercentCurve = curve }
                }
                .disabled(curve == nil || curve == model.preferences.storedPercentCurve)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 7)
        }
    }

    private var points: [PercentCurvePoint] { draft.map(\.value) }

    private func field(_ entry: DraftPoint, _ path: WritableKeyPath<PercentCurvePoint, Double>) -> Binding<Double> {
        Binding(
            get: { (draft.first { $0.id == entry.id }?.value ?? entry.value)[keyPath: path] },
            set: { newValue in
                if let index = draft.firstIndex(where: { $0.id == entry.id }) {
                    draft[index].value[keyPath: path] = newValue
                }
            }
        )
    }

    private var validationMessage: String? {
        do {
            _ = try PercentFanCurve(points: points)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
