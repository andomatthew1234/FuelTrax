import Foundation

/// The local grant has its own dates and never creates a StoreKit transaction.
public struct OnboardingTrial: Equatable, Sendable {
    public static let duration: TimeInterval = 72 * 60 * 60
    public let start: Date
    public let expiration: Date

    public init(start: Date) {
        self.start = start
        self.expiration = start.addingTimeInterval(Self.duration)
    }

    public func isActive(at date: Date) -> Bool {
        start <= date && date < expiration
    }

    public static func read(from defaults: UserDefaults, key: String) -> Self? {
        guard let dates = defaults.dictionary(forKey: key),
              let start = dates["start"] as? Date, let expiration = dates["expiration"] as? Date,
              expiration == start.addingTimeInterval(Self.duration) else { return nil }
        return Self(start: start)
    }

    /// Delivery and retries are serialised in the app's main-actor purchase store.
    @discardableResult
    public static func grantOnce(in defaults: UserDefaults, key: String, at date: Date) -> Self? {
        guard defaults.object(forKey: key) == nil else { return read(from: defaults, key: key) }
        let grant = Self(start: date)
        defaults.set(["start": grant.start, "expiration": grant.expiration], forKey: key)
        return grant
    }
}

public enum ProFeatureAccess: Equatable, Sendable {
    case free, trial, purchased

    public static func resolve(_ feature: ProFeature, purchasedIDs: Set<String>,
                               trial: OnboardingTrial?, at date: Date) -> Self {
        if ProCoverage.resolve(purchasedIDs)?.owns(introducedIn: feature.introducedIn) == true { return .purchased }
        return trial?.isActive(at: date) == true ? .trial : .free
    }
}
