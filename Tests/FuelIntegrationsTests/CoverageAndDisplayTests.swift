import XCTest
@testable import FuelIntegrations

final class CoverageAndDisplayTests: XCTestCase {
    private func id(_ kind: CoverageProduct.Kind, _ first: Int) -> String {
        CoverageProduct(kind, first: first).id
    }

    func testPurchaseExtendRestoreAndLaterBinary() throws {
        let base = try XCTUnwrap(ProCoverage.offer(for: [], release: 1))
        XCTAssertEqual(base.window, "v1–v6")
        let extensionPack = try XCTUnwrap(ProCoverage.offer(for: [base.id], release: 9))
        XCTAssertEqual(extensionPack.window, "v7–v8")
        let restored = try XCTUnwrap(ProCoverage.resolve([extensionPack.id, base.id]))
        XCTAssertEqual(restored.last, 8)
        XCTAssertTrue(ProFeature.allCases.allSatisfy { restored.owns(introducedIn: $0.introducedIn) })
        XCTAssertTrue(restored.owns(introducedIn: 8))
        XCTAssertFalse(restored.owns(introducedIn: 9))
        XCTAssertEqual(ProCoverage.offer(for: [extensionPack.id, base.id], release: 9)?.window, "v9–v10")
    }

    func testLateBuyerAndRevocation() throws {
        let base = try XCTUnwrap(ProCoverage.offer(for: [], release: 4))
        XCTAssertEqual(base.window, "v4–v9")
        let next = try XCTUnwrap(ProCoverage.offer(for: [base.id], release: 9))
        XCTAssertEqual(next.window, "v10–v11")
        XCTAssertTrue(try XCTUnwrap(ProCoverage.resolve([base.id])).owns(introducedIn: 1))
        XCTAssertNil(ProCoverage.resolve([next.id]))
        XCTAssertNil(ProCoverage.resolve(["fake.product.v1.v100"]))
    }

    func testRefundBreaksTheChainAndRebuyFillsIt() {
        let base = id(.pro, 1), middle = id(.extensionPack, 7), last = id(.extensionPack, 9)
        XCTAssertEqual(ProCoverage.resolve([base, middle, last])?.last, 10)
        XCTAssertEqual(ProCoverage.resolve([base, last])?.last, 6)
        XCTAssertEqual(ProCoverage.offer(for: [base, last], release: 9)?.id, middle)
        XCTAssertNil(ProCoverage.resolve([middle,last]))
    }

    func testOrphanExtensionCannotBeSoldAgainInsideALateBase() {
        // Refunding v1–v6 can leave v7–v8 owned on a later binary.
        XCTAssertNil(ProCoverage.offer(for: [id(.extensionPack, 7)], release: 4))
        XCTAssertEqual(ProCoverage.offer(for: [id(.extensionPack, 7)], release: 1)?.window, "v1–v6")
    }

    func testWidgetKeepsGapAndMissingPriceLabelsTogether() throws {
        var totals = FuelDisplayTotals(cost: 4.2, km: 24, tripCount: 2, missingCost: 1, partialTrips: 1)
        XCTAssertEqual(totals.qualifier, "Known spend · partial data")
        totals.missingCost = 0
        XCTAssertEqual(totals.qualifier, "Partial data")
        let old = Data(#"{"cost":0,"km":0,"tripCount":0,"missingCost":0,"missingDistance":0}"#.utf8)
        let restored = try JSONDecoder().decode(FuelDisplayTotals.self, from: old)
        XCTAssertNil(restored.partialTrips)
        XCTAssertNil(restored.qualifier)
    }

    func testFreshDayWithVehicleAndMissingData() throws {
        let today = Date(), car = UUID()
        let partial = FuelDisplayTotals(cost: 4.212, km: 24, tripCount: 2, missingCost: 1, missingDistance: 1)
        let snapshot = FuelDisplaySnapshot(day: today, updated: today, vehicles: [.init(id: car, name: "Prado", totals: partial)],
                                           household: partial, active: nil, lastTrip: nil, isDemo: true)
        XCTAssertNil(snapshot.today(vehicleID: UUID(), at: today))
        XCTAssertEqual(snapshot.today(vehicleID: car, at: today)?.qualifier, "Known spend")
        XCTAssertEqual(snapshot.today(vehicleID: nil, at: today)?.distanceLabel, "24 km known")
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: today))
        XCTAssertEqual(snapshot.today(vehicleID: car, at: tomorrow)?.tripCount, 0)
        XCTAssertNotEqual(FuelDisplayTotals(cost: 0, km: 0, tripCount: 1, missingCost: 1).costLabel, FuelDisplayTotals.money(0))
        let encoded = try JSONEncoder().encode(snapshot)
        XCTAssertEqual(try JSONDecoder().decode(FuelDisplaySnapshot.self, from: encoded), snapshot)
    }

    func testLegacyActiveDriveDecodesAndRoutesWithoutInventingMeasurements() throws {
        let raw = #"{"id":"655F3DA6-C52A-4B04-B9D3-D320188F7409","vehicle":"Prado","status":"Recording","km":0,"distanceKnown":false}"#
        let drive = try JSONDecoder().decode(FuelDisplayDrive.self, from: Data(raw.utf8))
        XCTAssertNil(drive.startedAt)
        XCTAssertNil(drive.appearance)
        XCTAssertNil(drive.cost)
        XCTAssertEqual(drive.costLabel, "Cost unavailable")
        XCTAssertEqual(drive.distanceLabel, "Distance pending")
        XCTAssertEqual(drive.fuelLabel, "Fuel pending")
        XCTAssertEqual(drive.drivingURL(isDemo: true).lastPathComponent, drive.id.uuidString)
        XCTAssertEqual(drive.drivingURL(isDemo: false).query, "demo=0")
    }

    func testAppearanceChangesRefreshActivityAndSurviveWidgetRoundTrip() throws {
        let date = Date(timeIntervalSinceReferenceDate: 100_000)
        let old = FuelDisplayDrive(id: UUID(), vehicle: "Prado", status: "Recording", km: 3,
                                   litres: 0.25, cost: 0.5, appearance: .prado)
        var painted = old
        painted.appearance?.paintID = "eclipse-black"
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: old, to: painted, lastSent: date, now: date), date)
        var photographed = painted
        photographed.appearance?.photoID = UUID().uuidString
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: painted, to: photographed, lastSent: date, now: date), date)
        let car = FuelDisplayVehicle(id: UUID(), name: "Prado", totals: .init(), appearance: photographed.appearance)
        let snapshot = FuelDisplaySnapshot(day: date, updated: date, vehicles: [car], household: .init(),
                                           active: photographed, lastTrip: nil, isDemo: false)
        let decoded = try JSONDecoder().decode(FuelDisplaySnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(decoded.vehicles.first?.appearance, photographed.appearance)
        XCTAssertEqual(decoded.active?.appearance, photographed.appearance)
        XCTAssertEqual(decoded.active?.cost, old.cost)
    }

    func testActivityCoalescesMeasurementChangesHonoursStatusAndDoesNotPublishElapsedSeconds() {
        let start = Date(timeIntervalSince1970: 1_795_000_000)
        let old = FuelDisplayDrive(id: UUID(), vehicle: "Prado", status: "Recording", km: 24,
                                   litres: 2.16, cost: 4.212, startedAt: start, fuelSource: "Estimated", measuredAt: start)
        let now = start.addingTimeInterval(1)
        var drive = old
        drive.measuredAt = now
        XCTAssertNil(DriveActivityUpdates.nextUpdate(from: old, to: drive, lastSent: start, now: now))
        drive.cost = 4.24
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: old, to: drive, lastSent: start, now: now),
                       start.addingTimeInterval(DriveActivityUpdates.minimumInterval))
        drive.fuelSource = "Partly estimated"
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: old, to: drive, lastSent: start, now: now), now)
        drive = old
        drive.measuredAt = start.addingTimeInterval(120)
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: old, to: drive, lastSent: start, now: drive.measuredAt!), drive.measuredAt)

        var withStop = old
        withStop.fuelStop = FuelStopPrompt(id: UUID(), phase: .suggested, station: "BP Clifton Hill",
                                           suggestedCentsPerLitre: 195.9, fuelType: "Diesel")
        XCTAssertEqual(withStop.fuelStop?.pricePerLitreLabel, "195.9 c/L")
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: old, to: withStop, lastSent: start, now: now), now)
        var entering = withStop
        entering.fuelStop?.phase = .enteringOnPhone
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: withStop, to: entering, lastSent: start, now: now), now)
        var approved = entering
        approved.fuelStop?.phase = .approved
        XCTAssertEqual(DriveActivityUpdates.nextUpdate(from: entering, to: approved, lastSent: start, now: now), now)
    }

    func testStationPumpPricesMatchesNearbyStationFallsBackDayAndPrefersFuelGrade() async throws {
        let catalogJSON = Data(#"""
        {
          "stations": {
            "vic-1": { "name": "BP Clifton Hill", "brand": "BP", "lat": -37.7880, "lng": 144.9990 },
            "vic-2": { "name": "Ampol Distant", "brand": "Ampol", "lat": -37.8100, "lng": 144.9600 }
          }
        }
        """#.utf8)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let stopDate = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15)))
        let boardJSON = Data(#"""
        {
          "date": "2026-12-13",
          "state": "VIC",
          "units": "tenths of a cent per litre",
          "s": [
            ["vic-1", {"DSL": 1959, "PDSL": 2099, "U91": 1829, "P98": 2069}]
          ]
        }
        """#.utf8)
        let fetch: (String) async throws -> Data = { path in
            if path == "catalog.json" { return catalogJSON }
            if path == "days/2026-12-14.json" { throw URLError(.fileDoesNotExist) }
            if path == "days/2026-12-13.json" { return boardJSON }
            throw URLError(.badURL)
        }
        let dieselQuotes = try await StationPumpPrices.lookup(
            name: "BP Clifton Hill", latitude: -37.7881, longitude: 144.9991,
            date: stopDate, fuel: "Diesel", fetch: fetch
        )
        XCTAssertEqual(dieselQuotes.map(\.id), ["DSL", "PDSL"])
        let preferredDiesel = try XCTUnwrap(StationPumpPrices.preferredQuote(from: dieselQuotes, fuel: "Diesel"))
        XCTAssertEqual(preferredDiesel.cents, 195.9, accuracy: 0.001)
        XCTAssertEqual(preferredDiesel.grade, "Diesel")

        let petrolQuotes = try await StationPumpPrices.lookup(
            name: "BP Service Station", latitude: -37.7881, longitude: 144.9991,
            date: stopDate, fuel: "Petrol", fetch: fetch
        )
        let preferredPetrol = try XCTUnwrap(StationPumpPrices.preferredQuote(from: petrolQuotes, fuel: "Petrol"))
        XCTAssertEqual(preferredPetrol.id, "U91")
        XCTAssertEqual(preferredPetrol.cents, 182.9, accuracy: 0.001)
        XCTAssertEqual(preferredPetrol.grade, "Unleaded 91")
    }
}
