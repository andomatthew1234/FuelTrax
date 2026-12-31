import Foundation

public enum FuelSensorKind: String, Codable, CaseIterable, Sendable {
    case rate = "Rate (L/h)"
    case counter = "Cumulative fuel (L)"
}

/// A vendor-documented unsigned, big-endian UDS data identifier on an ELM-compatible adapter.
/// The service byte is fixed to ReadDataByIdentifier. Profiles cannot inject ASCII commands.
public struct AdapterProfile: Codable, Equatable, Sendable {
    public var name: String
    public var serviceUUID: String
    public var notifyUUID: String
    public var writeUUID: String
    public var dataIdentifier: String
    public var byteCount: Int
    public var scale: Double
    public var kind: FuelSensorKind

    public init(name: String = "Veepeak OBDCheck BLE", serviceUUID: String = "FFF0", notifyUUID: String = "FFF1",
                writeUUID: String = "FFF2", dataIdentifier: String = "", byteCount: Int = 2,
                scale: Double = 0.05, kind: FuelSensorKind = .rate) {
        self.name = name
        self.serviceUUID = serviceUUID
        self.notifyUUID = notifyUUID
        self.writeUUID = writeUUID
        self.dataIdentifier = dataIdentifier.uppercased()
        self.byteCount = byteCount
        self.scale = scale
        self.kind = kind
    }

    public static let veepeak = AdapterProfile()
    public var isValid: Bool {
        let hex = Set("0123456789ABCDEFabcdef".utf8)
        func shortHex(_ text: String) -> Bool { text.utf8.count == 4 && text.utf8.allSatisfy(hex.contains) }
        func uuid(_ text: String) -> Bool { shortHex(text) || UUID(uuidString: text) != nil }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            uuid(serviceUUID) && uuid(notifyUUID) && uuid(writeUUID) &&
            (dataIdentifier.isEmpty || shortHex(dataIdentifier)) &&
            (1...4).contains(byteCount) && scale.isFinite && scale > 0 && scale <= 100
    }

    public var customQuery: String? { isValid && !dataIdentifier.isEmpty ? "22" + dataIdentifier.uppercased() : nil }
}

public struct AdapterBinding: Codable, Equatable {
    public var name: String
    public private(set) var vehicles: Set<UUID>
    public private(set) var profile: AdapterProfile
    private var vehicleProfiles: [UUID: AdapterProfile]?

    public init(name: String, vehicles: Set<UUID>, profile: AdapterProfile) {
        self.name = name
        self.vehicles = vehicles
        self.profile = profile
    }

    public mutating func associate(_ vehicle: UUID, profile: AdapterProfile) {
        var profiles = vehicleProfiles ?? [:]
        if profiles.isEmpty, vehicles.count == 1, let previous = vehicles.first {
            profiles[previous] = self.profile
        }
        profiles[vehicle] = profile
        vehicleProfiles = profiles
        vehicles.insert(vehicle)
        self.profile = profile
    }

    public mutating func forget(_ vehicle: UUID) {
        vehicles.remove(vehicle)
        vehicleProfiles?.removeValue(forKey: vehicle)
        if vehicles.count == 1, let remaining = vehicles.first, let saved = vehicleProfiles?[remaining] { profile = saved }
    }

    public func sensorProfile(for chosen: UUID?) -> AdapterProfile? {
        let vehicle = chosen ?? (vehicles.count == 1 ? vehicles.first : nil)
        guard let vehicle, vehicles.contains(vehicle) else { return nil }
        return vehicleProfiles?[vehicle] ?? (vehicles.count == 1 ? profile : nil)
    }
}

public enum OBDResponse {
    /// Accept one positive reply of the exact expected length. Multiple ECU replies are ambiguous
    /// with headers disabled. Errors, partial replies and negative responses yield no reading.
    public static func bytes(_ response: String, command: String, count: Int) -> [UInt8]? {
        let lines = response.uppercased().replacingOccurrences(of: ">", with: "")
            .components(separatedBy: .newlines)
            .map { $0.filter { !$0.isWhitespace } }
            .filter { !$0.isEmpty && $0 != command && $0 != "SEARCHING..." }
        guard lines.count == 1, let line = lines.first,
              command.hasPrefix("01") || command.hasPrefix("22") else { return nil }
        let prefix = (command.hasPrefix("01") ? "41" : "62") + command.dropFirst(2)
        guard line.hasPrefix(prefix), line.count == prefix.count + count * 2 else { return nil }
        let payload = Array(line.dropFirst(prefix.count).utf8)
        var bytes = [UInt8]()
        for i in stride(from: 0, to: payload.count, by: 2) {
            guard let octet = UInt8(String(decoding: payload[i..<i+2], as: UTF8.self), radix: 16) else { return nil }
            bytes.append(octet)
        }
        return bytes
    }

    /// Many ECUs may answer the supported-PIDs query. A union determines which PIDs to
    /// probe; live values still require one unambiguous, structurally valid response.
    public static func supportedMask(_ response: String, command: String) -> [UInt8]? {
        let lines = response.uppercased().replacingOccurrences(of: ">", with: "")
            .components(separatedBy: .newlines).map { $0.filter { !$0.isWhitespace } }
            .filter { !$0.isEmpty && $0 != command && $0 != "SEARCHING..." }
        guard !lines.isEmpty else { return nil }
        var mask = Array(repeating: UInt8(0), count: 4)
        for line in lines {
            guard let ecu = bytes(line, command: command, count: 4) else { return nil }
            for i in mask.indices { mask[i] |= ecu[i] }
        }
        return mask
    }

    public static func supports(pid: UInt8, base: UInt8, mask: [UInt8]) -> Bool {
        let offset = Int(pid) - Int(base) - 1
        guard mask.count == 4, (0..<32).contains(offset) else { return false }
        return mask[offset / 8] & (0x80 >> (offset % 8)) != 0
    }

    public static func unsigned(_ bytes: [UInt8]) -> Double {
        bytes.reduce(0) { $0 * 256 + Double($1) }
    }

    public static func rpm(_ response: String) -> Double? {
        guard let bytes = bytes(response, command: "010C", count: 2) else { return nil }
        let value = unsigned(bytes) / 4
        return value <= 15_000 ? value : nil
    }

    public static func rate(_ response: String) -> Double? {
        guard let bytes = bytes(response, command: "015E", count: 2) else { return nil }
        let value = unsigned(bytes) / 20
        return value <= 300 ? value : nil
    }

    /// Standard SAE J1979 PID 0110: Mass Air Flow sensor rate in grams per second (0–655.35 g/s).
    public static func mafGramsPerSecond(_ response: String) -> Double? {
        guard let bytes = bytes(response, command: "0110", count: 2) else { return nil }
        let value = unsigned(bytes) / 100
        return value.isFinite && value >= 0 && value <= 655.35 ? value : nil
    }

    /// Estimates fuel consumption (L/h) from Mass Air Flow (g/s) when direct PID 015E is unsupported.
    public static func fuelRateFromMAF(gramsPerSecond: Double, fuelType: String) -> Double? {
        guard gramsPerSecond.isFinite, gramsPerSecond >= 0, gramsPerSecond <= 655.35 else { return nil }
        let airFuelRatio: Double
        let densityGramsPerLitre: Double
        switch fuelType.lowercased() {
        case "diesel":
            airFuelRatio = 18.0
            densityGramsPerLitre = 835.0
        case "lpg":
            airFuelRatio = 15.5
            densityGramsPerLitre = 540.0
        case "e10":
            airFuelRatio = 14.1
            densityGramsPerLitre = 750.0
        default: // Petrol & Petrol Hybrid
            airFuelRatio = 14.7
            densityGramsPerLitre = 745.0
        }
        let litresPerHour = (gramsPerSecond * 3_600) / (airFuelRatio * densityGramsPerLitre)
        return litresPerHour.isFinite && litresPerHour <= 300 ? litresPerHour : nil
    }

    public static func custom(_ response: String, profile: AdapterProfile) -> Double? {
        guard let command = profile.customQuery, let bytes = bytes(response, command: command, count: profile.byteCount) else { return nil }
        let value = unsigned(bytes) * profile.scale
        return profile.kind == .rate && value > 300 ? nil : value
    }
}

public enum DriveTrace: String, CaseIterable, Sendable {
    case supported = "Supported fuel rate"
    case unsupported = "No fuel sensor"
    case interrupted = "Interrupted fuel rate"

    public func replay(into recorder: inout TripRecorder, vehicleID: UUID, ending end: Date, context: RecordingContext? = nil) {
        guard recorder.active == nil else { return }
        let start = end.addingTimeInterval(-120)
        recorder.start(at: start, chosen: vehicleID, context: context)
        for second in stride(from: 0, through: 120, by: 2) {
            let date = start.addingTimeInterval(Double(second))
            let point = TrackPoint(latitude: -37.82, longitude: 144.96 + Double(second) * 0.00015, timestamp: date)
            recorder.ingest(point, accuracy: 3, speed: 13.2, received: date)
            if self == .interrupted && second == 44 { recorder.disconnected(at: date) }
            let skipped = self == .interrupted && (44..<80).contains(second)
            let wire = self == .unsupported || skipped ? "NO DATA\r>" : "41 5E 00 D8\r>"
            if let litresPerHour = OBDResponse.rate(wire) { recorder.fuelRate(litresPerHour, at: date) }
        }
        recorder.finish(at: end)
    }
}
