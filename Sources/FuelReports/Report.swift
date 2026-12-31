import Foundation
import FuelCore

public enum ReportPeriod: String, CaseIterable, Identifiable {
    case day = "Day", week = "Week", month = "Month", year = "Year", custom = "Custom"
    public var id: Self { self }

    public func range(anchor: Date, through end: Date, calendar: Calendar = .current) -> Range<Date> {
        if self == .custom {
            let lower = calendar.startOfDay(for: min(anchor, end))
            let last = calendar.startOfDay(for: max(anchor, end))
            return lower..<(calendar.date(byAdding: .day, value: 1, to: last) ?? last)
        }
        let component: Calendar.Component = switch self {
        case .day, .custom: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
        let interval = calendar.dateInterval(of: component, for: anchor)
        return (interval?.start ?? anchor)..<(interval?.end ?? anchor)
    }
}

public struct TripSummary {
    public let count: Int
    public let cost: Double?
    public let litres: Double?
    public let km: Double?
    public let efficiency: Double?
    public let costPer100: Double?
    public let missingPrices: Int
    public let missingLitres: Int
    public let missingKM: Int
    public let partial: Int
    public let gaps: Int
    public let unpricedOrUnknown: Int
    public var hasIncompleteCost: Bool { unpricedOrUnknown > 0 }

    public init(_ trips: [Trip]) {
        // An empty period has a known zero total. A nonempty period with no readings is unknown.
        func sum(_ values: [Double?]) -> Double? {
            let known = values.compactMap { $0 }
            return known.isEmpty && !trips.isEmpty ? nil : known.reduce(0, +)
        }
        count = trips.count
        cost = sum(trips.map(\.cost))
        litres = sum(trips.map(\.litres))
        km = sum(trips.map(\.km))
        missingPrices = trips.filter { $0.price == nil && $0.fuelTypeAtRecording != "Electric" }.count
        missingLitres = trips.filter { $0.litres == nil }.count
        missingKM = trips.filter { $0.km == nil }.count
        partial = trips.filter(\.partial).count
        gaps = trips.filter(\.hasGap).count
        unpricedOrUnknown = trips.filter { $0.cost == nil }.count
        // Use only pairs with both readings. Include stationary fuel in the numerator.
        func rate(_ amount: (Trip) -> Double?) -> Double? {
            var distance = 0.0
            var value = 0.0
            for trip in trips {
                if let km = trip.km, let measurement = amount(trip) {
                    distance += km
                    value += measurement
                }
            }
            return distance > 0 ? value * 100 / distance : nil
        }
        efficiency = rate { $0.litres }
        costPer100 = rate { $0.cost }
    }
}

public struct FullTankInterval: Identifiable {
    public let start: FillUp
    public let additions: [FillUp]
    public let end: FillUp
    public let distance: Double
    public let litres: Double
    public var average: Double { litres * 100 / distance }
    public var id: UUID { end.id }

    public static func intervals(in fills: [FillUp], for vehicle: UUID) -> [Self] {
        let rows = fills.filter { $0.vehicleID == vehicle && ($0.litres != nil || $0.full || $0.odometer != nil) }
            .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }
        var result: [Self] = []
        var opening: FillUp?
        var additions: [FillUp] = []
        for fill in rows {
            if let start = opening {
                additions.append(fill)
                if fill.full, let from = start.odometer, let to = fill.odometer, from >= 0, to > from,
                   additions.allSatisfy({ ($0.litres ?? 0) > 0 }),
                   zip([start] + additions, additions).allSatisfy({ $0.date < $1.date }) {
                    let odometers = ([start] + additions).compactMap(\.odometer)
                    if zip(odometers, odometers.dropFirst()).allSatisfy({ $0 <= $1 }) {
                        result.append(Self(start: start, additions: additions, end: fill, distance: to - from,
                                           litres: additions.compactMap(\.litres).reduce(0, +)))
                    }
                }
            }
            if fill.full, let odometer = fill.odometer, odometer >= 0 {
                opening = fill
                additions = []
            }
        }
        return result.reversed()
    }
}

public enum TripExport {
    public static func csv(_ trips: [Trip], vehicles: [Vehicle]) -> String {
        let lookup = Dictionary(uniqueKeysWithValues: vehicles.map { ($0.id, $0.name) })
        func cell(_ value: String) -> String {
            // Protect spreadsheet apps from interpreting user-entered tags or names as formulae.
            var text = value
            if let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first,
               "=+-@".contains(first) { text = "'" + text }
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func number(_ value: Double?) -> String { value.map { String($0) } ?? "" }
        let iso = ISO8601DateFormatter()
        var lines = ["Start,End,Vehicle,Tag,Distance km,Fuel L,Price AUD/L,Cost AUD,Distance source,Fuel source,Recording gap,Partly estimated"]
        for trip in trips.sorted(by: { $0.start < $1.start }) {
            let vehicle = trip.vehicleID.flatMap { lookup[$0] } ?? "Needs Vehicle"
            let cells = [iso.string(from: trip.start), iso.string(from: trip.end), vehicle, trip.tag,
                         number(trip.km), number(trip.litres), number(trip.price), number(trip.cost),
                         trip.distanceSource, trip.fuelSource, trip.hasGap ? "Yes" : "No", trip.partial ? "Yes" : "No"]
            lines.append(cells.map(cell).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
