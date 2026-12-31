import SwiftUI
import SwiftData
import FuelCore
import FuelIntegrations

@Model
final class GarageRecord {
    @Attribute(.unique) var key: String
    var kind: String
    var payload: Data
    init(key: String, kind: String, payload: Data) {
        self.key = key; self.kind = kind; self.payload = payload
    }
}

@MainActor
final class GarageStore: ObservableObject {
    @Published private(set) var storedVehicles = [Vehicle]()
    var vehicles: [Vehicle] {
        storedVehicles.filter { !VehiclePresetRegistry.isArchived(id: $0.appearance.presetID) }
    }
    @Published private(set) var trips = [Trip]()
    @Published private(set) var fills = [FillUp]()
    @Published var error: String?
    let isDemo: Bool
    let hadStoreAtOpen: Bool
    private let siblingStoreURL: URL
    private var context: ModelContext?
    private var records = [String: GarageRecord]()
    var didChange: (() -> Void)?
    var activeVehicles: [Vehicle] { vehicles.filter { !$0.archived } }

    init(demo: Bool, directory: URL? = nil) {
        isDemo = demo
        let dir = directory ?? URL.applicationSupportDirectory.appending(path: "FuelTrax", directoryHint: .isDirectory)
        let url = dir.appending(path: demo ? "Examples.store" : "Garage.store")
        siblingStoreURL = dir.appending(path: demo ? "Garage.store" : "Examples.store")
        hadStoreAtOpen = FileManager.default.fileExists(atPath: url.path)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let config = ModelConfiguration(url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: GarageRecord.self, configurations: config)
            let db = ModelContext(container)
            db.autosaveEnabled = false
            context = db
            for item in try db.fetch(FetchDescriptor<GarageRecord>()) {
                records[item.key] = item
                switch item.kind {
                case "vehicle": storedVehicles.append(try JSONDecoder().decode(Vehicle.self, from: item.payload))
                case "trip": trips.append(try JSONDecoder().decode(Trip.self, from: item.payload))
                case "fill": fills.append(try JSONDecoder().decode(FillUp.self, from: item.payload))
                default: break
                }
            }
            sort()
            if demo && records.isEmpty { resetExamples() }
        } catch {
            context = nil
            self.error = "Your garage could not be opened. Reopen FuelTrax to try again. " + error.localizedDescription
        }
    }

    func vehicle(_ id: UUID?) -> Vehicle? { storedVehicles.first { $0.id == id } }
    func centsPerLitre(for id: UUID, at date: Date) -> Double? {
        fills.first { $0.vehicleID == id && $0.date <= date && $0.centsPerLitre != nil }?.centsPerLitre
    }
    func price(for id: UUID, at date: Date) -> Double? {
        centsPerLitre(for: id, at: date).map { $0 / 100 }
    }

    @discardableResult func saveOnboardingPrices(_ centsByVehicle: [UUID: Double], at date: Date = .now) -> Bool {
        var updates = [FillUp]()
        for (id, cents) in centsByVehicle {
            guard vehicle(id)?.archived == false, cents.isFinite, cents >= 0 else { return false }
            let current = centsPerLitre(for: id, at: date)
            guard current != cents else { continue }
            let effective = current == nil ? Calendar.current.startOfDay(for: date) : date
            updates.append(FillUp(vehicleID: id, date: effective, centsPerLitre: cents))
        }
        return updates.isEmpty || commit(fills: updates)
    }

    @discardableResult func save(_ vehicle: Vehicle, priceEntry: FillUp? = nil) -> Bool {
        var v = vehicle
        if let old = self.vehicle(v.id) {
            v.averages = old.averages
            if old.average != v.average { v.averages.append(AverageEntry(date: Date(), value: v.average)) }
        } else if v.averages.isEmpty {
            v.averages = [AverageEntry(date: .distantPast, value: v.average)]
        }
        return commit(vehicles: [v], fills: priceEntry.map { [$0] } ?? [])
    }
    @discardableResult func save(_ trip: Trip) -> Bool { commit(trips: [trip]) }
    @discardableResult func save(_ fill: FillUp) -> Bool { commit(fills: [fill]) }
    func delete(_ trip: Trip) {
        let key = "trip/" + trip.id.uuidString
        guard let context, let record = records[key] else { return }
        do {
            context.delete(record); try context.save()
            records.removeValue(forKey: key); trips.removeAll { $0.id == trip.id }; didChange?()
        } catch { context.rollback(); self.error = error.localizedDescription }
    }
    func delete(_ fill: FillUp) {
        let key = "fill/" + fill.id.uuidString
        guard let context, let record = records[key] else { return }
        do {
            context.delete(record); try context.save()
            records.removeValue(forKey: key); fills.removeAll { $0.id == fill.id }; didChange?()
        } catch { context.rollback(); self.error = error.localizedDescription }
    }

    struct GarageBackup: Codable {
        var version: Int = 1
        var exportedAt: Date = .now
        var vehicles: [Vehicle]
        var trips: [Trip]
        var fills: [FillUp]
    }

    func exportBackupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let backup = GarageBackup(vehicles: storedVehicles, trips: trips, fills: fills)
        return try encoder.encode(backup)
    }

    @discardableResult func importBackupData(_ data: Data) -> Bool {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let backup = try decoder.decode(GarageBackup.self, from: data)
            return commit(vehicles: backup.vehicles, trips: backup.trips, fills: backup.fills, replaceAll: true)
        } catch {
            self.error = "Couldn’t read backup file: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult func clearAllData() -> Bool {
        commit(vehicles: [], trips: [], fills: [], replaceAll: true)
    }
    private func commit(vehicles newVehicles: [Vehicle] = [], trips newTrips: [Trip] = [], fills newFills: [FillUp] = [], replaceAll: Bool = false) -> Bool {
        guard let context else { error = "Storage is unavailable. Reopen FuelTrax to try again."; return false }
        var pending = replaceAll ? [:] : records
        func stage<T: Encodable & Identifiable>(_ value: T, kind: String) throws where T.ID == UUID {
            let key = kind + "/" + value.id.uuidString
            let data = try JSONEncoder().encode(value)
            if let row = pending[key] { row.payload = data }
            else {
                let row = GarageRecord(key: key, kind: kind, payload: data)
                context.insert(row); pending[key] = row
            }
        }
        do {
            if replaceAll { for row in records.values { context.delete(row) } }
            for v in newVehicles { try stage(v, kind: "vehicle") }
            for t in newTrips { try stage(t, kind: "trip") }
            for f in newFills { try stage(f, kind: "fill") }
            try context.save()
        } catch { context.rollback(); self.error = error.localizedDescription; return false }
        // Photos have immutable IDs allocated on import. Release unreferenced files only
        // after the transaction succeeds, including when the sample garage is replaced.
        let previousPhotos = replaceAll || !newVehicles.isEmpty ? Set(storedVehicles.compactMap(\.appearance.photoID)) : []
        records = pending
        func merged<T: Identifiable>(_ old: [T], _ new: [T]) -> [T] {
            if replaceAll { return new }
            guard !new.isEmpty else { return old }
            let ids = Set(new.map(\.id))
            return old.filter { !ids.contains($0.id) } + new
        }
        storedVehicles = merged(storedVehicles, newVehicles)
        if !previousPhotos.isEmpty {
            releasePhotos(previousPhotos.subtracting(storedVehicles.compactMap(\.appearance.photoID)))
        }
        trips = merged(trips, newTrips)
        fills = merged(fills, newFills)
        sort(); didChange?()
        return true
    }
    private func releasePhotos(_ candidates: Set<String>) {
        guard !candidates.isEmpty else { return }
        var unused = candidates
        if FileManager.default.fileExists(atPath: siblingStoreURL.path) {
            // A restored/imported journal can reference the same local image from both garages.
            // If the other journal cannot be read, leave its files alone.
            do {
                let config = ModelConfiguration(url: siblingStoreURL, allowsSave: false, cloudKitDatabase: .none)
                let container = try ModelContainer(for: GarageRecord.self, configurations: config)
                let descriptor = FetchDescriptor<GarageRecord>(predicate: #Predicate { $0.kind == "vehicle" })
                let decoder = JSONDecoder()
                for record in try ModelContext(container).fetch(descriptor) {
                    if let id = try decoder.decode(Vehicle.self, from: record.payload).appearance.photoID {
                        unused.remove(id)
                    }
                }
            } catch { return }
        }
        for id in unused { VehiclePhotoFiles.remove(id: id) }
    }
    private func sort() {
        storedVehicles.sort { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
        trips.sort { $0.start > $1.start }; fills.sort { $0.date > $1.date }
    }

    @discardableResult func resetExamples() -> Bool {
        guard isDemo else { return false }
        let examples = Self.exampleContents()
        return commit(vehicles: examples.vehicles, trips: examples.trips, fills: examples.fills, replaceAll: true)
    }

    /// Construct demo values without opening a store. The tour can preview a receipt without persisting any data.
    static func exampleContents(now: Date = .now) -> (vehicles: [Vehicle], trips: [Trip], fills: [FillUp]) {
        let cal = Calendar.current, today = cal.startOfDay(for: now)
        func day(_ offset: Int, _ hour: Int = 8) -> Date {
            cal.date(byAdding: .hour, value: hour, to: cal.date(byAdding: .day, value: offset, to: today)!)!
        }
        var p = Vehicle(name: "Prado", make: "Toyota", model: "LandCruiser Prado 250", year: "2025", average: 9, mode: .dongle, appearance: .prado)
        var c = Vehicle(name: "City hatch", fuelType: "Petrol", make: "Mazda", model: "2", average: 6.2)
        p.averages = [AverageEntry(date: .distantPast, value: p.average)]
        c.averages = [AverageEntry(date: .distantPast, value: c.average)]
        var receipts: [FillUp] = []
        var drives: [Trip] = []
        for (car, price, volumes) in [(p, 195.0, [48.0, 18, 36]), (c, 184.9, [32, 12, 19])] {
            for (i, d) in [-20, -10, -2].enumerated() {
                receipts.append(FillUp(vehicleID: car.id, date: day(d), litres: volumes[i], centsPerLitre: price, odometer: i == 1 ? nil : Double(20000 + i * 300), full: i != 1))
            }
        }
        for (v, d, km, tag) in [(p,-8,32.4,"Commute"),(c,-4,18.2,"Errands"),(p,-2,24.6,"Commute"),(c,0,12.8,"Errands"),(p,0,24.0,"Commute")] {
            let start = d == 0 ? max(today, min(now, day(d, v == p ? 10 : 8)).addingTimeInterval(-1800)) : day(d)
            let recorded = v == p && d == -2
            let pump = receipts.last { $0.vehicleID == v.id && $0.date <= start }?.centsPerLitre
            drives.append(Trip(vehicleID: v.id, start: start, end: min(now, start.addingTimeInterval(1560)), average: v.average, price: pump.map { $0 / 100 }, originalKM: km, vehicleLitres: recorded ? 2.31 : nil, coveredKM: recorded ? km : nil, fuelComplete: recorded, fuelMethod: recorded ? "Simulated engine fuel rate" : "", tag: tag))
        }
        return ([p, c], drives, receipts)
    }
}
