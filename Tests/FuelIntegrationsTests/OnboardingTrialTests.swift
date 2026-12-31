import Foundation
import XCTest
@testable import FuelIntegrations

final class OnboardingTrialTests: XCTestCase {
    func testGrantPersistsBothDatesAndCannotRestart() throws {
        let suite = "FuelTrax.TrialTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_793_544_300.25)
        let key = "trial"
        XCTAssertNil(OnboardingTrial.read(from: defaults, key: key))
        let original = try XCTUnwrap(OnboardingTrial.grantOnce(in: defaults, key: key, at: start))
        XCTAssertEqual(original.expiration, start.addingTimeInterval(72 * 3600))

        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(OnboardingTrial.read(from: reopened, key: key), original)
        for retry in [start, start.addingTimeInterval(3600), original.expiration, original.expiration.addingTimeInterval(86_400)] {
            XCTAssertEqual(OnboardingTrial.grantOnce(in: reopened, key: key, at: retry), original)
        }
    }

    func testAccessPriorityAndExactBoundaryForEveryPaidFeature() {
        let grant = OnboardingTrial(start: Date(timeIntervalSince1970: 1_791_111_111))
        let purchased: Set = [CoverageProduct(.pro, first: 1).id]
        for feature in ProFeature.allCases {
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: [], trial: nil, at: grant.start), .free)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: [], trial: grant, at: grant.start.addingTimeInterval(-1)), .free)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: [], trial: grant, at: grant.start), .trial)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: [], trial: grant, at: grant.expiration.addingTimeInterval(-0.001)), .trial)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: [], trial: grant, at: grant.expiration), .free)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: purchased, trial: grant, at: grant.start), .purchased)
            XCTAssertEqual(ProFeatureAccess.resolve(feature, purchasedIDs: purchased, trial: grant, at: grant.expiration), .purchased)
        }
    }
}
