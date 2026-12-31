import XCTest
import FuelTracking

final class FuelStopDetectorTests: XCTestCase {
    func testOnlyOneLookupPerStopAndNewVisitAfterDeparture() {
        var detector = FuelStopDetector()
        let start = Date()
        func fix(_ seconds: Double, speed: Double = 0, accuracy: Double = 5, latitude: Double = -37.8) -> UUID? {
            detector.ingest(TrackPoint(latitude: latitude, longitude: 145, timestamp: start.addingTimeInterval(seconds)),
                            accuracy: accuracy, speed: speed)
        }
        XCTAssertNil(fix(0, speed: 18))
        XCTAssertNil(fix(10))
        XCTAssertNil(fix(60))
        let first = fix(100)
        XCTAssertNotNil(first)
        XCTAssertNil(fix(145))
        XCTAssertNil(fix(150, speed: 12))
        XCTAssertNil(fix(160, accuracy: 75))
        XCTAssertNil(fix(220))
        XCTAssertNil(fix(310)) // A long sampling gap breaks the stop.
        XCTAssertNil(fix(355))
        XCTAssertNil(fix(390, latitude: -37.801))
        XCTAssertNil(fix(435, latitude: -37.801))
        let second = fix(480, latitude: -37.801)
        XCTAssertNotNil(second)
        XCTAssertNotEqual(first, second)
    }
}
