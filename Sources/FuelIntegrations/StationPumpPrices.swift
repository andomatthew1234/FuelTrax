import CoreLocation
import Foundation

/// Daily Victorian station boards published by Aus Fuel Watch from Servo Saver.
public enum StationPumpPrices {
    public struct Quote: Identifiable, Codable, Hashable, Sendable {
        public let id: String
        public let cents: Double
        public let boardDate: String

        public init(id: String, cents: Double, boardDate: String) {
            self.id = id
            self.cents = cents
            self.boardDate = boardDate
        }

        public var grade: String {
            ["U91": "Unleaded 91", "P95": "Premium 95", "P98": "Premium 98",
             "E10": "E10", "LPG": "LPG",
             "DSL": "Diesel", "PDSL": "Premium diesel"][id] ?? id
        }

        public var shortGrade: String {
            StationPumpPrices.shortGradeLabel(for: id)
        }
    }

    public struct DailyPrice: Identifiable, Codable, Hashable, Sendable {
        public var id: String { date }
        public let date: String
        public let cents: Double

        public init(date: String, cents: Double) {
            self.date = date
            self.cents = cents
        }
    }

    public struct NearbyStation: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let brand: String?
        public let latitude: Double
        public let longitude: Double
        public let distanceMeters: Double
        public let quotes: [Quote]
        public let boardDate: String?
        public let priceHistory: [String: [DailyPrice]]

        public init(id: String, name: String, brand: String?, latitude: Double, longitude: Double,
                    distanceMeters: Double, quotes: [Quote], boardDate: String?,
                    priceHistory: [String: [DailyPrice]] = [:]) {
            self.id = id
            self.name = name
            self.brand = brand
            self.latitude = latitude
            self.longitude = longitude
            self.distanceMeters = distanceMeters
            self.quotes = quotes
            self.boardDate = boardDate
            self.priceHistory = priceHistory
        }

        public func quote(for gradeID: String) -> Quote? {
            if gradeID == StationPumpPrices.allDieselGradeID {
                return quotes.first(where: { $0.id == "DSL" }) ?? quotes.first(where: { $0.id == "PDSL" })
            }
            return quotes.first(where: { $0.id == gradeID })
        }

        public func history(for gradeID: String) -> [DailyPrice] {
            let resolvedID = quote(for: gradeID)?.id ?? gradeID
            return priceHistory[resolvedID] ?? []
        }

        public func preferredQuote(for fuel: String) -> Quote? {
            StationPumpPrices.preferredQuote(from: quotes, fuel: fuel)
        }
    }

    public static let allDieselGradeID = "ALL_DSL"
    public static let gradeOrder = ["U91", "P95", "P98", "E10", "DSL", "PDSL", "LPG"]

    public static func shortGradeLabel(for id: String) -> String {
        switch id {
        case allDieselGradeID: return "Any diesel"
        case "U91": return "U91"
        case "P95": return "95"
        case "P98": return "98"
        case "E10": return "E10"
        case "DSL": return "Diesel"
        case "PDSL": return "P-Diesel"
        case "LPG": return "LPG"
        default: return id
        }
    }

    public static func preferredGradeID(for fuel: String) -> String {
        switch fuel.lowercased() {
        case "diesel": return allDieselGradeID
        case "e10": return "E10"
        case "lpg": return "LPG"
        default: return "U91"
        }
    }

    public static func isWithinVictoria(latitude: Double, longitude: Double) -> Bool {
        (-39.3 ... -33.9).contains(latitude) && (140.9 ... 150.1).contains(longitude)
    }

    public static func preferredQuote(from quotes: [Quote], fuel: String) -> Quote? {
        guard !quotes.isEmpty else { return nil }
        let preferredIDs: [String]
        switch fuel.lowercased() {
        case "diesel": preferredIDs = ["DSL", "PDSL"]
        case "e10": preferredIDs = ["E10", "U91"]
        case "lpg": preferredIDs = ["LPG"]
        default: preferredIDs = ["U91", "P95", "P98", "E10"]
        }
        for id in preferredIDs {
            if let match = quotes.first(where: { $0.id == id }) { return match }
        }
        return quotes.first
    }

    struct Station: Decodable, Sendable {
        let name: String
        let brand: String?
        let lat, lng: Double?
    }

    struct Catalog: Decodable, Sendable {
        let stations: [String: Station]
    }

    struct Board: Decodable, Sendable {
        let date, state, units: String
        let s: [Row]

        struct Row: Decodable, Sendable {
            let id: String
            let prices: [String: Int]
            init(from decoder: Decoder) throws {
                var fields = try decoder.unkeyedContainer()
                id = try fields.decode(String.self)
                prices = try fields.decode([String: Int].self)
            }
        }

        func quotes(stationID: String, fuel: String, day: String) -> [Quote] {
            guard state == "VIC", date == day, units == "tenths of a cent per litre",
                  let row = s.first(where: { $0.id == stationID }) else { return [] }
            let grades: [String]
            switch fuel.lowercased() {
            case "diesel": grades = ["DSL", "PDSL"]
            case "petrol", "petrol hybrid": grades = ["U91", "P95", "P98", "E10"]
            case "lpg": grades = ["LPG"]
            case "e10": grades = ["E10"]
            default: grades = []
            }
            return grades.compactMap { grade in
                guard let value = row.prices[grade], (1...9999).contains(value) else { return nil }
                return Quote(id: grade, cents: Double(value) / 10, boardDate: date)
            }
        }

        func allQuotes(for row: Row) -> [Quote] {
            guard state == "VIC", units == "tenths of a cent per litre" else { return [] }
            let order = StationPumpPrices.gradeOrder
            let sortedKeys = row.prices.keys.sorted { lhs, rhs in
                let li = order.firstIndex(of: lhs) ?? Int.max
                let ri = order.firstIndex(of: rhs) ?? Int.max
                return li != ri ? li < ri : lhs < rhs
            }
            return sortedKeys.compactMap { grade in
                guard let value = row.prices[grade], (1...9999).contains(value) else { return nil }
                return Quote(id: grade, cents: Double(value) / 10, boardDate: date)
            }
        }
    }

    private actor Cache {
        private var catalog: (value: Catalog, fetchedAt: Date)?
        private var boards: [String: (value: Board, fetchedAt: Date)] = [:]
        private let ttl: TimeInterval = 15 * 60

        func cachedCatalog(now: Date) -> Catalog? {
            guard let entry = catalog, now.timeIntervalSince(entry.fetchedAt) < ttl else { return nil }
            return entry.value
        }

        func storeCatalog(_ value: Catalog, now: Date) {
            catalog = (value, now)
        }

        func cachedBoard(for day: String, now: Date) -> Board? {
            guard let entry = boards[day], now.timeIntervalSince(entry.fetchedAt) < ttl else { return nil }
            return entry.value
        }

        func storeBoard(_ value: Board, for day: String, now: Date) {
            boards[day] = (value, now)
        }
    }

    private static let cache = Cache()

    private static func fetchCatalogAndBoards(date: Date,
                                              daysBack: Int,
                                              overrideFetch: ((String) async throws -> Data)?) async throws -> (Catalog, [Board]) {
        let base = URL(string: "https://erad84.github.io/aus-fuel-watch/v1/stations/VIC/")!
        func fetch(_ file: String) async throws -> Data {
            if let overrideFetch { return try await overrideFetch(file) }
            let request = URLRequest(url: base.appendingPathComponent(file), timeoutInterval: 10)
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            if status == 404 { throw URLError(.fileDoesNotExist) }
            guard status == 200 else { throw URLError(.badServerResponse) }
            return data
        }

        let now = Date()
        let catalog: Catalog
        if overrideFetch == nil, let cached = await cache.cachedCatalog(now: now) {
            catalog = cached
        } else {
            let decoded = try JSONDecoder().decode(Catalog.self, from: await fetch("catalog.json"))
            if overrideFetch == nil { await cache.storeCatalog(decoded, now: now) }
            catalog = decoded
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy-MM-dd"

        var boards: [Board] = []
        for offset in 0..<max(1, daysBack) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: date) else { continue }
            let key = format.string(from: day)
            if overrideFetch == nil, let cached = await cache.cachedBoard(for: key, now: now) {
                boards.append(cached)
                continue
            }
            do {
                let board = try JSONDecoder().decode(Board.self, from: await fetch("days/\(key).json"))
                if overrideFetch == nil { await cache.storeBoard(board, for: key, now: now) }
                boards.append(board)
            } catch let error as URLError where error.code == .fileDoesNotExist { continue }
            catch {
                // If we already have at least one recent board, ignore transient older-day errors.
                if boards.isEmpty { throw error }
            }
        }
        return (catalog, boards)
    }

    static func match(_ stations: [String: Station], name: String, latitude: Double, longitude: Double) -> String? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        let nearby = stations.compactMap { id, station -> (String, Station, Double)? in
            guard let lat = station.lat, let lng = station.lng else { return nil }
            let distance = location.distance(from: CLLocation(latitude: lat, longitude: lng))
            return distance <= 250 ? (id, station, distance) : nil
        }
        func normalized(_ text: String) -> String {
            text.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let target = normalized(name)
        let named = nearby.filter { item in
            let brand = normalized(item.1.brand ?? "")
            return normalized(item.1.name) == target || (brand.count >= 2 && target.hasPrefix(brand))
        }
        if let closestNamed = named.min(by: { $0.2 < $1.2 }) { return closestNamed.0 }
        let veryClose = nearby.filter { $0.2 <= 30 }
        return veryClose.count == 1 ? veryClose[0].0 : nil
    }

    public static func lookup(name: String, latitude: Double, longitude: Double, date: Date, fuel: String,
                              fetch overrideFetch: ((String) async throws -> Data)? = nil) async throws -> [Quote] {
        guard isWithinVictoria(latitude: latitude, longitude: longitude) else { return [] }
        let (catalog, boards) = try await fetchCatalogAndBoards(date: date, daysBack: 2, overrideFetch: overrideFetch)
        guard let id = match(catalog.stations, name: name, latitude: latitude, longitude: longitude) else { return [] }
        for board in boards {
            let quotes = board.quotes(stationID: id, fuel: fuel, day: board.date)
            if !quotes.isEmpty { return quotes }
        }
        return []
    }

    public static func nearbyStations(latitude: Double, longitude: Double,
                                      radiusMeters: Double = 10_000,
                                      maxResults: Int = 120,
                                      date: Date = .now,
                                      fetch overrideFetch: ((String) async throws -> Data)? = nil) async throws -> [NearbyStation] {
        guard isWithinVictoria(latitude: latitude, longitude: longitude) else { return [] }
        let (catalog, boards) = try await fetchCatalogAndBoards(date: date, daysBack: 5, overrideFetch: overrideFetch)

        // Merge the last 5 days of boards newest-first so each station keeps its most recent known price per grade
        // and records a 5-day price history per grade for price-change trends.
        var mergedQuotesByStation: [String: [String: Quote]] = [:]
        var historyByStation: [String: [String: [DailyPrice]]] = [:]
        var latestDateByStation: [String: String] = [:]
        for board in boards {
            for row in board.s {
                let quotes = board.allQuotes(for: row)
                guard !quotes.isEmpty else { continue }
                var existing = mergedQuotesByStation[row.id] ?? [:]
                var stationHistory = historyByStation[row.id] ?? [:]
                for quote in quotes {
                    if existing[quote.id] == nil {
                        existing[quote.id] = quote
                    }
                    stationHistory[quote.id, default: []].append(DailyPrice(date: board.date, cents: quote.cents))
                }
                mergedQuotesByStation[row.id] = existing
                historyByStation[row.id] = stationHistory
                if latestDateByStation[row.id] == nil {
                    latestDateByStation[row.id] = board.date
                }
            }
        }

        let order = StationPumpPrices.gradeOrder
        let origin = CLLocation(latitude: latitude, longitude: longitude)

        let allWithDistance: [(String, Station, Double, Double, Double, [Quote], String?, [String: [DailyPrice]])] = catalog.stations.compactMap { id, station in
            guard let lat = station.lat, let lng = station.lng else { return nil }
            let quoteMap = mergedQuotesByStation[id] ?? [:]
            let sortedQuotes = quoteMap.values.sorted { lhs, rhs in
                let li = order.firstIndex(of: lhs.id) ?? Int.max
                let ri = order.firstIndex(of: rhs.id) ?? Int.max
                return li != ri ? li < ri : lhs.id < rhs.id
            }
            let rawHistory = historyByStation[id] ?? [:]
            let chronologicalHistory = rawHistory.mapValues { entries in
                entries.sorted { $0.date < $1.date }
            }
            let dist = origin.distance(from: CLLocation(latitude: lat, longitude: lng))
            return (id, station, lat, lng, dist, sortedQuotes, latestDateByStation[id] ?? boards.first?.date, chronologicalHistory)
        }

        let effectiveRadius: Double
        let withinPrimary = allWithDistance.filter { $0.4 <= radiusMeters }
        if withinPrimary.count >= 8 || radiusMeters >= 35_000 {
            effectiveRadius = radiusMeters
        } else {
            effectiveRadius = 35_000
        }

        let sorted = allWithDistance
            .filter { $0.4 <= effectiveRadius }
            .sorted { $0.4 < $1.4 }
            .prefix(maxResults)

        return sorted.map { id, station, lat, lng, dist, quotes, boardDate, history in
            NearbyStation(
                id: id,
                name: station.name,
                brand: station.brand,
                latitude: lat,
                longitude: lng,
                distanceMeters: dist,
                quotes: quotes,
                boardDate: boardDate,
                priceHistory: history
            )
        }
    }
}
