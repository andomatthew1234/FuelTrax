import Foundation
import XCTest
@testable import FuelTracking

final class LiveJourneyTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 750_000_000)

    @discardableResult
    private func fix(_ recorder: inout TripRecorder, _ seconds: Double, _ longitude: Double, speed: Double = 12) -> Bool {
        let date = start.addingTimeInterval(seconds)
        return recorder.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: date),
                               accuracy: 3, speed: speed, received: date)
    }

    func testTemporaryGeometryNeverReachesTheJournalOrReceipt() throws {
        var recorder = TripRecorder()
        recorder.start(at: start)
        XCTAssertTrue(fix(&recorder, 0, 144))
        XCTAssertTrue(fix(&recorder, 10, 144.001))
        XCTAssertTrue(fix(&recorder, 20, 144.001, speed: 0))
        XCTAssertEqual(recorder.liveJourney.lines.map(\.points.count), [2])
        XCTAssertEqual(recorder.liveJourney.latestFix?.timestamp, start.addingTimeInterval(20))
        XCTAssertEqual(recorder.liveJourney.firstFix?.longitude, 144)

        let journal = try JSONEncoder().encode(recorder)
        XCTAssertFalse(String(decoding: journal, as: UTF8.self).contains("longitude"))
        var restored = try JSONDecoder().decode(TripRecorder.self, from: journal)
        restored.recover()
        XCTAssertNil(restored.liveJourney.latestFix)
        XCTAssertEqual(restored.active?.measuredKM, recorder.active?.measuredKM)

        recorder.finish(at: start.addingTimeInterval(30))
        XCTAssertTrue(recorder.liveJourney.lines.isEmpty)
        XCTAssertNil(recorder.liveJourney.latestFix)
        XCTAssertNil(recorder.liveJourney.firstFix)
        XCTAssertEqual(recorder.completed.first?.route, [])
    }

    func testChangingRoutePrivacyNeverBackfillsEarlierTemporaryCoordinates() throws {
        var recorder = TripRecorder()
        recorder.start(at: start)
        fix(&recorder, 0, 144)
        recorder.storeRoute = true
        fix(&recorder, 10, 144.001)
        fix(&recorder, 20, 144.002)
        var restored = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(recorder))
        restored.recover()
        XCTAssertEqual(restored.liveJourney.lines.first?.points.map(\.longitude), [144.001, 144.002])
        fix(&restored, 30, 144.003)
        XCTAssertEqual(restored.liveJourney.lines.map(\.points.count), [2, 1])

        recorder.storeRoute = false
        XCTAssertEqual(recorder.active?.route, [])
        XCTAssertEqual(recorder.liveJourney.lines.first?.points.count, 3)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(recorder), as: UTF8.self).contains("latitude"))
        recorder.storeRoute = true
        fix(&recorder, 30, 144.003)
        recorder.finish(at: start.addingTimeInterval(31))
        XCTAssertEqual(recorder.completed.first?.route.map(\.longitude), [144.003])
    }

    func testMapBreaksAtLostSignalAndNeverPlotsRejectedFixes() {
        var recorder = TripRecorder()
        recorder.start(at: start)
        fix(&recorder, 0, 144)
        fix(&recorder, 10, 144.001)
        XCTAssertFalse(fix(&recorder, 11, 145))
        XCTAssertEqual(recorder.liveJourney.latestFix?.longitude, 144.001)
        fix(&recorder, 110, 145)
        fix(&recorder, 120, 145.001)
        recorder.lostLocation()
        fix(&recorder, 125, 146)
        XCTAssertEqual(recorder.liveJourney.lines.map { $0.points.map(\.longitude) },
                       [[144, 144.001], [145, 145.001], [146]])
    }

    func testLongJourneyJoinsChunksOnlyWithinTheSameLeg() {
        var recorder = TripRecorder()
        recorder.start(at: start)
        for index in 0...130 {
            XCTAssertTrue(fix(&recorder, Double(index), 144 + Double(index) * 0.0001))
        }
        recorder.lostLocation()
        XCTAssertTrue(fix(&recorder, 135, 145))
        let lines = recorder.liveJourney.lines
        XCTAssertEqual(lines.map(\.points.count), [128, 4, 1])
        XCTAssertEqual(lines[0].points.last, lines[1].points.first)
        XCTAssertNotEqual(lines[1].points.last, lines[2].points.first)
        XCTAssertEqual(lines.map(\.id), [0, 1, 2])
    }
}
