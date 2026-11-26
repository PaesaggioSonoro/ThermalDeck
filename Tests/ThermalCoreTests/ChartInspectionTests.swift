import Foundation
import Testing
@testable import ThermalCore

@Test func chartInspectionFindsNearbyRealSamplesIncludingZeroAndLeavesGapsEmpty() {
    let start = Date(timeIntervalSinceReferenceDate: 20_000)
    func point(_ offset: Double, _ value: Double, _ key: SeriesKey, segment: Int = 1) -> PlotPoint {
        PlotPoint(date: start.addingTimeInterval(offset), value: value, key: key, segment: segment)
    }
    let points = [point(10, 51, .cpu), point(20, 61, .cpu, segment: 2),
                  point(10, 45, .gpu), point(20, 0, .fan(.init(rawValue: 0)))]
    let near = PlotPoint.nearest(to: start.addingTimeInterval(19), in: points, tolerance: 2)
    #expect(near.count == 2)
    #expect(near.first { $0.key == .cpu }?.value == 61)
    #expect(near.first { $0.key == .fan(.init(rawValue: 0)) }?.value == 0)
    #expect(near.allSatisfy { $0.date == start.addingTimeInterval(20) })
    #expect(PlotPoint.nearest(to: start.addingTimeInterval(15), in: points, tolerance: 2).isEmpty)
    let tie = PlotPoint.nearest(to: start.addingTimeInterval(15), in: Array(points.reversed()), tolerance: 5)
    #expect(tie.first { $0.key == .cpu }?.value == 51)
    #expect(PlotPoint.nearest(to: start, in: points, tolerance: .nan).isEmpty)
}
