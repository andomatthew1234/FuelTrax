import Charts
import SwiftUI
import FuelCore
import FuelReports

struct SpendTrendChart: View {
    let trips: [Trip]
    let range: Range<Date>
    let period: ReportPeriod
    var compact = false

    var body: some View {
        let series = SpendingSeries(trips: trips, range: range, period: period)
        let buckets = series.buckets
        let hasTrips = buckets.contains { $0.trips > 0 }
        let peak = buckets.compactMap(\.cost).max() ?? 0
        let tickStep = max(1, Int(ceil(Double(buckets.count) / (period == .week ? 7 : 5))))
        let labels = buckets.indices.filter { $0.isMultiple(of: tickStep) }.map { midpoint(buckets[$0]) }
        Chart(buckets) { bucket in
            if let cost = bucket.cost, cost > 0 {
                let margin = bucket.end.timeIntervalSince(bucket.start) * 0.15
                RectangleMark(xStart: .value("From", bucket.start.addingTimeInterval(margin)),
                              xEnd: .value("Through", bucket.end.addingTimeInterval(-margin)),
                              yStart: .value("Zero", 0.0),
                              yEnd: .value("Fuel spend", cost))
                .cornerRadius(compact ? 2 : 3)
                .foregroundStyle(Color.fuelAction)
                .accessibilityLabel(axisLabel(bucket.start, unit: series.unit, spoken: true))
                .accessibilityValue(FuelFormat.money(cost) + (bucket.missingCosts == 0 ? "" : ", incomplete"))
            } else if bucket.trips > 0 {
                PointMark(x: .value("Time", midpoint(bucket)), y: .value("Fuel spend", 0))
                    .symbol(bucket.cost == nil ? .diamond : .circle)
                    .symbolSize(19).foregroundStyle(Color.secondary)
                    .accessibilityLabel(axisLabel(bucket.start, unit: series.unit, spoken: true))
                    .accessibilityValue(bucket.cost == nil ? "Cost unknown" : FuelFormat.money(0))
            }
        }
        .chartXScale(domain: range.lowerBound...range.upperBound)
        .chartYScale(domain: 0...max(1, peak * 1.1))
        .chartXAxis {
            AxisMarks(values: labels) { value in
                AxisValueLabel(collisionResolution: .greedy) {
                    if let date = value.as(Date.self) { Text(axisLabel(date, unit: series.unit)) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 2 : 3)) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel(format: .currency(code: "AUD").precision(.fractionLength(0...2)))
            }
        }
        .overlay {
            if !hasTrips && !compact {
                Text("No trips in this period").font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).background(.background)
            }
        }
        .frame(height: compact ? 70 : 142)
        .accessibilityLabel("Fuel spending")
    }

    private func midpoint(_ bucket: SpendingSeries.Bucket) -> Date {
        bucket.start.addingTimeInterval(bucket.end.timeIntervalSince(bucket.start) / 2)
    }

    private func axisLabel(_ date: Date, unit: Calendar.Component, spoken: Bool = false) -> String {
        switch unit {
        case .hour: date.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)))
        case .month:
            if spoken { date.formatted(.dateTime.month(.wide).year()) }
            else if period == .custom { date.formatted(.dateTime.month(.abbreviated).year(.twoDigits)) }
            else { date.formatted(.dateTime.month(.abbreviated)) }
        case .year: date.formatted(.dateTime.year())
        default:
            if spoken { date.formatted(date: .abbreviated, time: .omitted) }
            else if period == .week { date.formatted(.dateTime.weekday(.narrow)) }
            else if period == .custom { date.formatted(.dateTime.day().month(.abbreviated)) }
            else { date.formatted(.dateTime.day()) }
        }
    }
}
