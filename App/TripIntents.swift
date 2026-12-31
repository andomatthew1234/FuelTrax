import AppIntents
import FuelCore

struct GarageCarEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "FuelTrax Vehicle")
    static var defaultQuery = GarageCarQuery()
    var id: UUID
    var name: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)") }
}
struct GarageCarQuery: EntityQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [GarageCarEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }
    @MainActor func suggestedEntities() async throws -> [GarageCarEntity] {
        FuelRuntime.shared.store.activeVehicles.map { GarageCarEntity(id: $0.id, name: $0.name) }
    }
}

struct StartDrivingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Start Driving"
    static var description = IntentDescription("Confirm that you’re ready to start recording a drive.")
    static var openAppWhenRun: Bool { true }
    @Parameter(title: "Vehicle") var vehicle: GarageCarEntity?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let runtime = FuelRuntime.shared
        guard runtime.tracker.active == nil else { return .result(dialog: "A drive is already recording.") }
        let demo = runtime.demo
        if #available(iOS 18.0, *) {
            try await requestConfirmation(actionName: .start, dialog: "Start recording this drive?")
        } else {
            try await requestConfirmation(result: .result(dialog: "Start recording this drive?"))
        }
        guard runtime.demo == demo, runtime.tracker.active == nil else {
            return .result(dialog: "The drive or garage changed. Check Today in FuelTrax.")
        }
        if let vehicle {
            guard runtime.store.activeVehicles.contains(where: { $0.id == vehicle.id }) else {
                return .result(dialog: "Choose a vehicle from your current garage.")
            }
            runtime.tracker.start(vehicleID: vehicle.id)
        } else {
            runtime.startDriving()
        }
        await runtime.publish()
        guard runtime.tracker.active != nil else { return .result(dialog: "Open FuelTrax to start driving.") }
        _ = await DisplayBridge.shared.startActivityFromIntent()
        return .result(dialog: "Recording your drive.")
    }
}

struct StopDrivingIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop Driving"
    static var description = IntentDescription("Confirm that you’re finished and end the current drive.")
    static var openAppWhenRun: Bool { true }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let runtime = FuelRuntime.shared
        guard let id = runtime.tracker.active?.id else { return .result(dialog: "No drive is recording.") }
        if #available(iOS 18.0, *) {
            try await requestConfirmation(
                actionName: .custom(acceptLabel: "Stop Driving", acceptAlternatives: [], denyLabel: "Keep Recording", denyAlternatives: []),
                dialog: "Stop recording this drive?"
            )
        } else {
            try await requestConfirmation(result: .result(dialog: "Stop recording this drive?"))
        }
        guard runtime.tracker.active?.id == id else { return .result(dialog: "That drive has already ended.") }
        runtime.tracker.end()
        await runtime.publish()
        return .result(dialog: "Drive stopped.")
    }
}

struct FuelShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartDrivingIntent(), phrases: ["Start driving with \(.applicationName)"], shortTitle: "Start Driving", systemImageName: "play.fill")
        AppShortcut(intent: StopDrivingIntent(), phrases: ["Stop driving with \(.applicationName)"], shortTitle: "Stop Driving", systemImageName: "stop.fill")
        AppShortcut(intent: ShowStartRecommendationIntent(), phrases: ["Suggest a drive in \(.applicationName)"], shortTitle: "Start Recommendation", systemImageName: "car.side")
        AppShortcut(intent: ShowActiveTripIntent(), phrases: ["Show my drive in \(.applicationName)"], shortTitle: "Show Active Trip", systemImageName: "car.fill")
    }
}
