#if os(iOS)
import ActivityKit
import Foundation

public enum FuelActivityBrand {
    public static var markURL: URL? { Bundle.module.url(forResource: "FuelTraxMark", withExtension: "png") }
}

public struct DriveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var drive: FuelDisplayDrive
        public init(drive: FuelDisplayDrive) { self.drive = drive }
    }
    public var tripID: UUID
    public var isDemo: Bool
    public init(tripID: UUID, isDemo: Bool) {
        self.tripID = tripID
        self.isDemo = isDemo
    }
}
#endif

#if os(iOS)
public struct StartRecommendation: ActivityAttributes {
    public struct Car: Codable, Hashable, Identifiable {
        public let id: UUID
        public let name: String
        public init(id: UUID, name: String) { self.id = id; self.name = name }
    }
    public struct ContentState: Codable, Hashable {
        public let recent: [Car]
        public var selected: Car?
        public init(recent: [Car], selected: Car?) { self.recent = recent; self.selected = selected }
    }
    public let session: UUID
    public let demo: Bool
    public let expires: Date
    public init(session: UUID, demo: Bool, expires: Date) {
        self.session = session
        self.demo = demo
        self.expires = expires
    }
    public var pickerURL: URL { URL(string: "fueltrax://start-recommendation/" + session.uuidString)! }
}
#endif
