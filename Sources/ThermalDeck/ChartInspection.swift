import Charts
import SwiftUI
import ThermalCore

extension View {
    func curveTemperatureAxis(_ unit: TemperatureUnit) -> some View {
        chartXScale(domain: unit.displayValue(20)...unit.displayValue(100))
            .chartXAxis {
                AxisMarks(values: [20.0, 40, 60, 80, 100].map(unit.displayValue)) { value in
                    let displayed = value.as(Double.self) ?? 0
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: displayed == unit.displayValue(100) ? .topTrailing :
                                    displayed == unit.displayValue(20) ? .topLeading : .top) {
                        Text(displayed.formatted(.number.precision(.fractionLength(0))))
                    }
                }
            }
    }

    func chartPointerSelection<Value: Plottable>(
        _ selection: Binding<Value?>, onSelect: ((Value) -> Void)? = nil
    ) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                let frame = proxy.plotFrame.map { geometry[$0] }
                let select: (CGPoint, Bool) -> Void = { location, committed in
                    guard let frame, frame.contains(location),
                          let value = proxy.value(atX: location.x - frame.minX, as: Value.self) else {
                        selection.wrappedValue = nil
                        return
                    }
                    selection.wrappedValue = value
                    if committed { onSelect?(value) }
                }
                Rectangle().fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover(coordinateSpace: .local) { phase in
                        switch phase {
                        case .active(let location):
                            select(location, false)
                        case .ended:
                            selection.wrappedValue = nil
                        }
                    }
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { select($0.location, true) }
                        .onEnded { select($0.location, true) })
                    .accessibilityHidden(true)
            }
        }
    }
}

struct ChartInspection: View {
    struct Row: Identifiable {
        var id: String { label }
        let label: String
        let value: String
        let color: Color
    }

    let title: String
    let rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).monospacedDigit()
            if rows.isEmpty {
                Text("No samples at this time").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Circle().fill(row.color).frame(width: 6, height: 6)
                    Text(row.label)
                    Spacer(minLength: 12)
                    Text(row.value).monospacedDigit()
                }
                .font(.caption)
            }
        }
        .padding(10)
        .frame(minWidth: 160, alignment: .leading)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
        .allowsHitTesting(false)
    }
}
