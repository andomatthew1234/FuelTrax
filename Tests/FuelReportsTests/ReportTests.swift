import XCTest
import FuelCore
@testable import FuelReports

final class ReportTests: XCTestCase {
    private let car = UUID()
    private let time = Date(timeIntervalSince1970: 1_760_000_000)
    private func trip(_ km: Double?, _ litres: Double?, _ price: Double?) -> Trip {
        Trip(vehicleID: car, start: time, end: time, price: price, originalKM: km, enteredLitres: litres)
    }

    func testYearAndDailyChartBucketsRespectCalendarBoundariesAndMissingCosts() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Melbourne"))
        let start = try XCTUnwrap(calendar.date(from: .init(year: 2026, month: 10, day: 4)))
        let day = ReportPeriod.day.range(anchor: start, through: start, calendar: calendar)
        let year = ReportPeriod.year.range(anchor: start, through: start, calendar: calendar)
        var measured = trip(10, 2, 1.95)
        measured.start = start.addingTimeInterval(30)
        var unpriced = measured
        unpriced.price = nil
        unpriced.start = start.addingTimeInterval(3 * 3600)
        var outside = measured
        outside.start = day.upperBound
        let chart = SpendingSeries(trips: [outside, unpriced, measured], range: day,
                                   period: .day, calendar: calendar)
        XCTAssertEqual(chart.buckets.count, 23)
        XCTAssertEqual(chart.buckets.compactMap(\.cost).reduce(0, +), 3.9, accuracy: 0.00001)
        XCTAssertEqual(chart.buckets[0].trips, 1)
        XCTAssertEqual(chart.buckets[1].cost, 0)
        XCTAssertNil(chart.buckets[3].cost)
        XCTAssertEqual(chart.buckets[3].missingCosts, 1)
        let months = SpendingSeries(trips: [measured, unpriced], range: year,
                                    period: .year, calendar: calendar)
        XCTAssertEqual(months.buckets.count, 12)
        XCTAssertEqual(months.buckets[9].trips, 2)
        XCTAssertEqual(months.buckets[9].missingCosts, 1)
        XCTAssertEqual(months.buckets[9].cost, 3.9)
    }

    func testWeightedMetricsUseOnlyPairedReadingsAndIncludeIdlingFuel() throws {
        let rows = [trip(90, 8, 2), trip(10, 2, 1), trip(0, 1, 2), trip(400, nil, 1), trip(nil, 4, nil)]
        let summary = TripSummary(rows)
        XCTAssertEqual(try XCTUnwrap(summary.efficiency), 11, accuracy: 1e-10)
        XCTAssertEqual(try XCTUnwrap(summary.costPer100), 20, accuracy: 1e-10)
        XCTAssertEqual(summary.cost, 20)
        XCTAssertEqual(summary.litres, 15)
        XCTAssertEqual(summary.km, 500)
        XCTAssertEqual(summary.missingPrices, 1)
        XCTAssertEqual(summary.missingLitres, 1)
        XCTAssertEqual(summary.missingKM, 1)
        XCTAssertTrue(summary.hasIncompleteCost)
    }

    func testUnknownVersusZeroAndPrecisionBeforeRounding() {
        XCTAssertNil(TripSummary([trip(1, nil, 2)]).cost)
        XCTAssertEqual(TripSummary([]).cost, 0)
        XCTAssertEqual(TripSummary([trip(0, 0, 2)]).cost, 0)
        XCTAssertNil(TripSummary([trip(0, 2, 2)]).efficiency)
        let each = trip(1, 0.006, 1)
        XCTAssertEqual(FuelFormat.money(TripSummary([each, each, each]).cost!), "A$0.02")
    }

    func testLearnIncludesAllPartialFillsAndOnlySameVehicle() throws {
        func fill(_ day: Int, _ litres: Double?, _ odo: Double?, full: Bool, vehicle: UUID? = nil) -> FillUp {
            FillUp(vehicleID: vehicle ?? car, date: time.addingTimeInterval(Double(day) * 86_400),
                   litres: litres, centsPerLitre: 195, odometer: odo, full: full)
        }
        let fills = [fill(0, 90, 1_000, full: true), fill(1, 10, nil, full: false),
                     fill(2, nil, nil, full: false), // Price update
                     fill(3, 200, 5_100, full: true, vehicle: UUID()),
                     fill(4, 20, 1_300, full: true)]
        let interval = try XCTUnwrap(FullTankInterval.intervals(in: fills.reversed(), for: car).first)
        XCTAssertEqual(interval.distance, 300)
        XCTAssertEqual(interval.litres, 30)
        XCTAssertEqual(interval.average, 10)
        XCTAssertEqual(interval.additions.count, 2)
    }

    func testLearnRejectsReversedOdometerAndIncompletePartial() {
        let a = FillUp(vehicleID: car, date: time, litres: 50, odometer: 100, full: true)
        var b = FillUp(vehicleID: car, date: time.addingTimeInterval(1), litres: 5, odometer: 350)
        let c = FillUp(vehicleID: car, date: time.addingTimeInterval(2), litres: 30, odometer: 300, full: true)
        XCTAssertTrue(FullTankInterval.intervals(in: [a,b,c], for: car).isEmpty)
        b.litres = nil
        b.odometer = 200
        XCTAssertTrue(FullTankInterval.intervals(in: [a,b,c], for: car).isEmpty)
    }

    func testInclusiveCustomPeriodRespectsMelbourneDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Melbourne"))
        let morning = try XCTUnwrap(calendar.date(from: .init(year: 2025, month: 10, day: 5, hour: 8)))
        let window = ReportPeriod.custom.range(anchor: morning, through: morning, calendar: calendar)
        XCTAssertEqual(window.upperBound.timeIntervalSince(window.lowerBound), 23 * 3_600)
        XCTAssertTrue(window.contains(morning))
        XCTAssertFalse(window.contains(window.upperBound))
    }

    func testCSVPreservesUnknownsSourcesAndEscapesTags() {
        var row = trip(0, 1, nil)
        row.tag = "=SUM(1,2)"
        let text = TripExport.csv([row], vehicles: [Vehicle(id: car, name: "The \"Big\" Car")])
        XCTAssertTrue(text.contains("\"The \"\"Big\"\" Car\""))
        XCTAssertTrue(text.contains("\"'=SUM(1,2)\""))
        XCTAssertTrue(text.contains("\"0.0\",\"1.0\",\"\",\"\""))
        XCTAssertTrue(text.contains("\"GPS\",\"Manual\""))
    }

    func testReceiptCandidatesRespectPumpUnitsAndLabels() throws {
        let receipt = ReceiptReading(lines: ["UNLEADED 24.50 L @ 195.0 c/L", "SUBTOTAL $44.99", "TOTAL AUD $47.78"])
        XCTAssertEqual(receipt.litres, 24.5)
        XCTAssertEqual(receipt.centsPerLitre, 195)
        XCTAssertEqual(receipt.total, 47.78)
        let dollars = ReceiptReading(lines: ["LITRES: 4.2", "$/L: 1.959", "AMOUNT PAID $8.23"])
        XCTAssertEqual(dollars.litres, 4.2)
        XCTAssertEqual(try XCTUnwrap(dollars.centsPerLitre), 195.9, accuracy: 1e-9)
        XCTAssertEqual(dollars.total, 8.23)
        let split = ReceiptReading(lines: ["Volume", "21.4 L", "Unit price", "$1.95", "TOTAL", "$41.73"])
        XCTAssertEqual(split.litres, 21.4)
        XCTAssertEqual(split.centsPerLitre, 195)
        XCTAssertEqual(split.total, 41.73)
        let unknown = ReceiptReading(lines: ["Store 123", "AUTH 12345", "195.9 / L", "SUBTOTAL 14.29", "GST TOTAL $3.20"])
        XCTAssertNil(unknown.litres)
        XCTAssertNil(unknown.centsPerLitre)
        XCTAssertNil(unknown.total)
    }
}
