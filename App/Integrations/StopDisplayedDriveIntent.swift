import AppIntents
import Foundation

/// WidgetKit routes this Live Activity button to the main app, which owns the recorder.
struct StopDisplayedDriveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Driving"
    static let isDiscoverable = false

    @Parameter(title: "Drive") var driveID: String
    @Parameter(title: "Demo garage") var isDemo: Bool

    init() {}

    init(driveID: UUID, isDemo: Bool) {
        self.driveID = driveID.uuidString
        self.isDemo = isDemo
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        let runtime = FuelRuntime.shared
        // A delayed tap on an older Lock Screen card must only stop its own drive.
        if let expected = UUID(uuidString: driveID), runtime.demo == isDemo, runtime.tracker.active?.id == expected {
            runtime.tracker.end()
        }
        await runtime.publish()
        #endif
        return .result()
    }
}

struct ShowStartRecommendationIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Show Start Recommendation"
    static let description = IntentDescription("Handle a CarPlay connection using your automatic start preference.")
    @MainActor func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        let runtime = FuelRuntime.shared
        let started = try await runtime.handleCarPlayConnected()
        if started || runtime.tracker.active != nil {
            await runtime.publish()
            await DisplayBridge.shared.startActivityFromIntent()
        }
        #endif
        return .result()
    }
}

struct EndStartRecommendationIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "End Start Recommendation"
    static let description = IntentDescription("Clear the start reminder when CarPlay disconnects.")
    @MainActor func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        await FuelRuntime.shared.carPlayDisconnected()
        #endif
        return .result()
    }
}

enum RecommendationAction: String, AppEnum {
    case cycle, play, dismiss
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Recommendation action"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [.cycle: "Change car", .play: "Start trip now", .dismiss: "Dismiss"]
}

struct RecommendationButtonIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Use Start Recommendation"
    static let isDiscoverable = false
    @Parameter(title: "Session") var session: String
    @Parameter(title: "Action") var action: RecommendationAction
    @Parameter(title: "Selected vehicle") var vehicleID: String?
    init() {}
    init(_ action: RecommendationAction, session: UUID, vehicleID: UUID? = nil) {
        self.action = action
        self.session = session.uuidString
        self.vehicleID = vehicleID?.uuidString
    }
    @MainActor func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        if let id = UUID(uuidString: session) {
            await FuelRuntime.shared.useRecommendation(id, action: action, vehicleID: vehicleID.flatMap(UUID.init(uuidString:)))
        }
        #endif
        return .result()
    }
}

struct ApproveFuelStopLaterIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Approve fill-up and enter later"
    static let isDiscoverable = false
    @Parameter(title: "Stop") var stopID: String
    init() {}
    init(_ id: UUID) { stopID = id.uuidString }
    @MainActor func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        if let id = UUID(uuidString: stopID) {
            FuelRuntime.shared.approveFuelStopForLater(id)
            await FuelRuntime.shared.publish()
        }
        #endif
        return .result()
    }
}

struct DismissFuelStopIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Dismiss fuel stop"
    static let isDiscoverable = false
    @Parameter(title: "Stop") var stopID: String
    init() {}
    init(_ id: UUID) { stopID = id.uuidString }
    @MainActor func perform() async throws -> some IntentResult {
        #if !FUELTRAX_WIDGET
        if let id = UUID(uuidString: stopID) {
            FuelRuntime.shared.dismissFuelStop(id)
            await FuelRuntime.shared.publish()
        }
        #endif
        return .result()
    }
}
