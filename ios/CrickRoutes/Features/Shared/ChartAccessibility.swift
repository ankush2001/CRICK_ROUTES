import SwiftUI
import Accessibility

/// VoiceOver "Audio Graph" and chart summary for the app's small one-series charts: one
/// category per point (a session or an innings) and one numeric value.
struct SeriesChartDescriptor: AXChartDescriptorRepresentable {
    struct Point {
        let label: String
        let value: Double
        /// Spoken after the value, e.g. "14 balls, medium confidence" or "not out".
        var detail: String = ""
    }

    let title: String
    let summary: String
    let xTitle: String
    let yTitle: String
    let yRange: ClosedRange<Double>
    let points: [Point]

    func makeChartDescriptor() -> AXChartDescriptor {
        let x = AXCategoricalDataAxisDescriptor(title: xTitle, categoryOrder: points.map(\.label))
        let y = AXNumericDataAxisDescriptor(title: yTitle, range: yRange, gridlinePositions: []) { value in
            "\(Int(value.rounded()))"
        }
        let series = AXDataSeriesDescriptor(name: yTitle, isContinuous: false, dataPoints: points.map {
            AXDataPoint(x: $0.label, y: $0.value, additionalValues: [], label: $0.detail.isEmpty ? nil : $0.detail)
        })
        return AXChartDescriptor(title: title, summary: summary, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}
