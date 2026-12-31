import Foundation

public enum ProductRelease {
    /// Changes only for a new paid product major, independently of the build or marketing version.
    public static let current = 1
}

public enum ProFeature: String, CaseIterable, Sendable {
    case reports, csv, profiles, learn, scanner, planner, budgets, commutes, appTheme

    public var introducedIn: Int {
        switch self {
        case .reports, .csv, .profiles, .learn, .scanner, .planner, .budgets, .commutes, .appTheme: return 1
        }
    }
}

public struct CoverageProduct: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case pro, extensionPack = "extend" }
    public let kind: Kind
    public let first: Int
    public var last: Int { first + (kind == .pro ? 5 : 1) }
    public var id: String { "dev.fueltrax.pro.\(kind.rawValue).v\(first).v\(last)" }
    public var window: String { "v\(first)–v\(last)" }

    public init(_ kind: Kind, first: Int) {
        self.kind = kind
        self.first = first
    }

    /// Immutable SKUs. Keep prior products here after each release so a restored transaction
    /// means the same thing in every binary. v4 is included for local late-buyer testing.
    public static let catalogue: [Self] =
        [Self(.pro, first: 1), Self(.pro, first: 4)] +
        [7, 9, 10, 11, 12, 13, 14].map { Self(.extensionPack, first: $0) }
}

public struct ProCoverage: Equatable, Sendable {
    public let first: Int
    public let last: Int
    /// Buying the current release includes all features already shipped by that release.
    public func owns(introducedIn release: Int) -> Bool { (1...last).contains(release) }

    public static func resolve(_ ids: Set<String>, catalogue: [CoverageProduct] = CoverageProduct.catalogue) -> Self? {
        let purchased = catalogue.filter { ids.contains($0.id) }
        let extensions = purchased.filter { $0.kind == .extensionPack }
        // StoreKit may redeliver transactions out of order, and a base or extension may be refunded.
        // A gap can only be filled by a purchased, adjacent coverage window.
        return purchased.filter { $0.kind == .pro }.map { base in
            var last = base.last
            while let next = extensions.first(where: { $0.first == last + 1 }) {
                last = next.last
            }
            return Self(first: base.first, last: last)
        }.sorted { a, b in a.last == b.last ? a.first < b.first : a.last > b.last }.first
    }

    public static func offer(for ids: Set<String>, release: Int, catalogue: [CoverageProduct] = CoverageProduct.catalogue) -> CoverageProduct? {
        let coverage = resolve(ids, catalogue: catalogue)
        let desired = coverage.map { CoverageProduct(.extensionPack, first: $0.last + 1) }
            ?? CoverageProduct(.pro, first: release)
        let range = desired.first...desired.last
        let overlapsPurchase = catalogue.contains { product in
            ids.contains(product.id) && range.overlaps(product.first...product.last)
        }
        guard !overlapsPurchase else { return nil }
        return catalogue.first { $0 == desired }
    }
}
