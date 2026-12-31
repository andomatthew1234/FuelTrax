import Foundation
import FuelCore

/// Calendar-aligned chart buckets use the same unrounded costs as the trip summary.
public struct SpendingSeries {
    public struct Bucket: Identifiable {
        public let start: Date
        public let end: Date
        public let trips: Int
        public let missingCosts: Int
        public let cost: Double?
        public var id: Date { start }
    }

    public let unit: Calendar.Component
    public let buckets: [Bucket]

    public init(trips: [Trip], range: Range<Date>, period: ReportPeriod, calendar: Calendar = .current) {
        let days = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 0
        let unit: Calendar.Component = switch period {
        case .day: .hour
        case .week, .month: .day
        case .year: .month
        case .custom where days <= 1: .hour
        case .custom where days <= 45: .day
        case .custom where days <= 730: .month
        case .custom: .year
        }
        self.unit = unit
        let years = calendar.dateComponents([.year], from: range.lowerBound, to: range.upperBound).year ?? 0
        let step = unit == .year ? max(1, (years + 23) / 24) : 1
        let rows = trips.filter { range.contains($0.start) }.sorted { $0.start < $1.start }
        var index = rows.startIndex
        var cursor = calendar.dateInterval(of: unit, for: range.lowerBound)?.start ?? range.lowerBound
        var result: [Bucket] = []
        while cursor < range.upperBound {
            guard let next = calendar.date(byAdding: unit, value: step, to: cursor), next > cursor else { break }
            let start = max(cursor, range.lowerBound)
            let end = min(next, range.upperBound)
            let first = index
            var known = 0.0
            var missing = 0
            while index < rows.endIndex, rows[index].start < end {
                if let cost = rows[index].cost { known += cost }
                else { missing += 1 }
                index += 1
            }
            let count = index - first
            result.append(Bucket(start: start, end: end, trips: count, missingCosts: missing,
                                 cost: count > 0 && count == missing ? nil : known))
            cursor = next
        }
        self.buckets = result
    }
}
