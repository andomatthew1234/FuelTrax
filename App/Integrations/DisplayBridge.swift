import ActivityKit
import AppIntents
import Combine
import FuelIntegrations
import UIKit
import WidgetKit

@MainActor
final class DisplayBridge: ObservableObject {
    static let shared = DisplayBridge()
    @Published private(set) var snapshot = DisplaySnapshotFile.read() ?? .empty
    @Published private(set) var activityStatus = "Ready"
    @Published private(set) var snapshotError: String?
    private var savedSnapshot: FuelDisplaySnapshot?
    private var lastRequest: UUID?
    private var failedRequest: (drive: UUID, date: Date)?
    private var lastUpdate: (id: String, date: Date)?
    private var worker: Task<Void, Never>?
    private var pending = false
    private var explicitStart = false
    private var delayedUpdate: Task<Void, Never>?
    private var delayedUntil: Date?

    func publish(_ newSnapshot: FuelDisplaySnapshot) async {
        snapshot = newSnapshot
        persistIfNeeded(newSnapshot)
        await reconcile()
    }

    private func persistIfNeeded(_ value: FuelDisplaySnapshot) {
        let previous = savedSnapshot
        let totalsChanged = previous?.day != value.day || previous?.household != value.household
            || previous?.vehicles != value.vehicles || previous?.isDemo != value.isDemo
        let activeDriveChanged = previous?.active?.id != value.active?.id
        let fuelStopChanged = previous?.active?.fuelStop != value.active?.fuelStop
            || previous?.active?.fuelStopID != value.active?.fuelStopID
        let selectionChanged = previous?.drivingVehicleID != value.drivingVehicleID
            || previous?.lastTrip != value.lastTrip || activeDriveChanged || fuelStopChanged
        let activeReadingDue = previous?.active != value.active
            && value.updated.timeIntervalSince(previous?.updated ?? .distantPast) >= DriveActivityUpdates.minimumInterval
        guard totalsChanged || selectionChanged || activeReadingDue else { return }
        do {
            try DisplaySnapshotFile.write(value)
            savedSnapshot = value
            snapshotError = nil
            if totalsChanged || activeDriveChanged || fuelStopChanged { WidgetCenter.shared.reloadTimelines(ofKind: "FuelToday") }
        } catch {
            snapshotError = "Shared display data could not be saved. Check the App Group signing settings."
        }
    }

    @discardableResult
    func startActivityFromIntent() async -> String {
        await reconcile(explicit: true)
        return activityStatus
    }

    // ActivityKit calls suspend. A later stop or garage change must finish reconciling
    // before the caller (including a background button intent) returns to the system.
    private func reconcile(explicit: Bool = false) async {
        pending = true
        explicitStart = explicitStart || explicit
        if let worker { await worker.value; return }
        let work = Task { @MainActor in
            while pending {
                pending = false
                let shouldStart = explicitStart
                explicitStart = false
                await applyLatest(explicit: shouldStart)
            }
            worker = nil
        }
        worker = work
        await work.value
    }

    private func cancelDelay() {
        delayedUpdate?.cancel()
        delayedUpdate = nil
        delayedUntil = nil
    }

    private func update(at date: Date) {
        if delayedUntil == date { return }
        cancelDelay()
        delayedUntil = date
        delayedUpdate = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow))) }
            catch { return }
            self?.delayedUntil = nil
            await self?.reconcile()
        }
    }

    private func applyLatest(explicit: Bool) async {
        let state = snapshot
        let now = Date()
        var current: Activity<DriveActivityAttributes>?
        for activity in Activity<DriveActivityAttributes>.activities {
            if current == nil, activity.attributes.tripID == state.active?.id,
               activity.attributes.isDemo == state.isDemo,
               activity.activityState == .active || activity.activityState == .stale {
                current = activity
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard state.active?.id == snapshot.active?.id, state.isDemo == snapshot.isDemo else { return }
        guard let drive = state.active else {
            cancelDelay()
            lastRequest = nil
            failedRequest = nil
            lastUpdate = nil
            activityStatus = "Tap Start Driving to record a drive."
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            cancelDelay()
            activityStatus = "Live Activities are disabled. Enable them in iPhone Settings for FuelTrax."
            return
        }
        let observedAt = drive.measuredAt ?? state.updated
        let content = ActivityContent(state: DriveActivityAttributes.ContentState(drive: drive),
                                      staleDate: observedAt.addingTimeInterval(DriveActivityUpdates.freshnessInterval))
        if let current {
            let lastSent = current.id == lastUpdate?.id ? lastUpdate?.date ?? .distantPast : .distantPast
            if let due = DriveActivityUpdates.nextUpdate(from: current.content.state.drive, to: drive,
                                                         lastSent: lastSent, now: now) {
                if due > now {
                    update(at: due)
                } else {
                    cancelDelay()
                    await current.update(content)
                    lastUpdate = (current.id, now)
                }
            } else {
                cancelDelay()
            }
            activityStatus = "Showing your current drive."
            return
        }
        cancelDelay()
        guard explicit || (UIApplication.shared.applicationState == .active && lastRequest != drive.id) else {
            activityStatus = "Recording. Run Show Active Trip in Shortcuts to show its Live Activity."
            return
        }
        if !explicit, let failedRequest, failedRequest.drive == drive.id, now.timeIntervalSince(failedRequest.date) < 60 {
            return
        }
        do {
            let activity = try Activity.request(attributes: DriveActivityAttributes(tripID: drive.id, isDemo: state.isDemo),
                                                content: content, pushType: nil)
            lastRequest = drive.id
            failedRequest = nil
            lastUpdate = (activity.id, now)
            activityStatus = "Showing your current drive."
        } catch {
            failedRequest = (drive.id, now)
            activityStatus = "Live Activity unavailable. \(error.localizedDescription)"
        }
    }
}

struct ShowActiveTripIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Show Active Trip"
    static var description = IntentDescription("Show the recording FuelTrax trip on your Lock Screen and in CarPlay.")
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await FuelRuntime.shared.publish()
        let result = await DisplayBridge.shared.startActivityFromIntent()
        return .result(dialog: "\(result)")
    }
}
