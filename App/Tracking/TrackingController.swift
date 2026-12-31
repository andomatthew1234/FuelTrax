import Combine
import CoreLocation
import Foundation
import FuelTracking
import UIKit

private extension CLAuthorizationStatus {
    var permitsLocation: Bool { self == .authorizedAlways || self == .authorizedWhenInUse }
}

@MainActor
final class TrackingController: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = TrackingController(isDemo: false)
    static let demo = TrackingController(isDemo: true)
    let isDemo: Bool
    let adapter: BluetoothAdapter
    @Published private(set) var active: ActiveRecording?
    @Published private(set) var completed = [RecordingResult]()
    @Published private(set) var nextVehicleID: UUID?
    @Published private(set) var distanceEnabled: Bool
    @Published private(set) var saveRoute: Bool
    @Published private(set) var locationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var precise = true
    @Published private(set) var locationMessage: String?
    @Published private(set) var storageMessage: String?

    var onAcceptedFix: ((ActiveRecording, CLLocation) -> Void)?
    var onObservedLocation: ((ActiveRecording, CLLocation) -> Void)?
    private let defaults: UserDefaults
    private let journal: URL
    private var recorder: TripRecorder
    private var location: CLLocationManager?
    private var stoppedFixRequest: CLLocationManager?
    private var lastStoppedFixRequest: Date?
    private var isSuspended = false
    private var dongleVehicles: Set<UUID> = []
    private var foregroundObserver: NSObjectProtocol?
    private var backgroundObserver: NSObjectProtocol?
    private var pendingJournalWrite: Task<Void, Never>?
    private var capturingLocation = false
    private var contextForDrive: ((UUID?, Date) -> RecordingContext)?
    private var demoSampling: Task<Void, Never>?
    private var qualityCheck: Task<Void, Never>?
    private var qualityCheckAt: Date?

    private init(isDemo: Bool) {
        self.isDemo = isDemo
        let environment = isDemo ? "demo" : "real"
        var domain = "FuelTrax." + environment + ".tracking"
        var root = URL.applicationSupportDirectory
        #if DEBUG
        if let value = ProcessInfo.processInfo.environment["FUELTRAX_TEST_GARAGE"], let testID = UUID(uuidString: value) {
            domain += ".test." + testID.uuidString
            root.append(path: "UITests/" + testID.uuidString)
        }
        #endif
        let defaults = UserDefaults(suiteName: domain) ?? .standard
        self.defaults = defaults
        let captureDistance = defaults.object(forKey: "distance") as? Bool ?? true
        distanceEnabled = captureDistance
        adapter = BluetoothAdapter(defaults: defaults, simulated: isDemo)
        let directory = root.appending(path: "FuelTraxTracking")
        journal = directory.appending(path: isDemo ? "demo.json" : "garage.json")
        var restored = TripRecorder()
        var readError: String?
        if FileManager.default.fileExists(atPath: journal.path) {
            do { restored = try JSONDecoder().decode(TripRecorder.self, from: Data(contentsOf: journal)) }
            catch { readError = "Could not read the active recording. " + error.localizedDescription }
        }
        if isDemo {
            DemoDrive.recover(&restored, at: Date(), locationEnabled: captureDistance)
        } else {
            restored.recover()
        }
        recorder = restored
        saveRoute = restored.storeRoute
        super.init()
        storageMessage = readError
        adapter.onConnected = { [weak self] id in
            guard let self, self.acceptsMeasurements(from: id), self.recorder.reconnected() else { return }
            self.update()
        }
        adapter.onFuel = { [weak self] id, value, kind, resolution, date in
            guard let self, self.acceptsMeasurements(from: id) else { return }
            let accepted = kind == .rate ? self.recorder.fuelRate(value, at: date)
                : self.recorder.fuelCounter(value, resolution: resolution, at: date)
            if accepted { self.measured() }
        }
        adapter.onEngineRPM = { [weak self] id, rpm, date in
            guard let self, self.acceptsMeasurements(from: id),
                  self.recorder.engineRPM(rpm, at: date) else { return }
            self.measured()
        }
        adapter.onLost = { [weak self] id, date in
            guard let self, self.acceptsMeasurements(from: id) else { return }
            self.recorder.disconnected(at: date)
            self.update()
        }
        if !isDemo {
            let manager = CLLocationManager()
            manager.delegate = self
            manager.activityType = .automotiveNavigation
            manager.desiredAccuracy = kCLLocationAccuracyBest
            // Zero-speed fixes distinguish a stop from a gap in location coverage.
            manager.distanceFilter = kCLDistanceFilterNone
            manager.pausesLocationUpdatesAutomatically = false
            manager.showsBackgroundLocationIndicator = true
            location = manager
            // Retire a system wake registration left by an older installation.
            if defaults.bool(forKey: "phone") {
                manager.stopMonitoringSignificantLocationChanges()
                defaults.removeObject(forKey: "phone")
            }
            foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                                                   object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if self?.pendingJournalWrite != nil { self?.persistJournal() }
            }
        }
        update(persist: readError == nil && restored.active != nil)
        refresh()
    }

    func setDongleVehicles(_ ids: Set<UUID>) {
        dongleVehicles = ids
        syncAdapter()
    }

    func configureDriveContext(_ provider: @escaping (UUID?, Date) -> RecordingContext) {
        contextForDrive = provider
        if let active = recorder.active, active.context?.isHybrid == nil {
            recorder.restoreContextIfMissing(provider(active.vehicleID, active.startedAt))
            update()
        }
        syncDemoSampling()
        syncAdapter()
    }

    var gpsStatusLabel: String {
        if !distanceEnabled { return "GPS off · Enter distance after the drive" }
        if isDemo { return "Simulated GPS" }
        switch locationStatus {
        case .denied, .restricted: return "GPS unavailable · Enter distance after the drive"
        case .notDetermined: return "Waiting for location access"
        default: break
        }
        if locationMessage != nil || active?.locationIsStale(at: .now) == true { return "GPS signal unavailable" }
        if !precise { return "Approximate GPS location" }
        return active?.measuredKM == nil ? "Waiting for GPS" : "GPS recording"
    }

    var liveJourney: LiveJourney { recorder.liveJourney }

    var latestAvailableLocation: CLLocation? {
        var candidates: [CLLocation] = []
        if let managerFix = location?.location,
           (-90...90).contains(managerFix.coordinate.latitude),
           (-180...180).contains(managerFix.coordinate.longitude),
           (0...1_000).contains(managerFix.horizontalAccuracy) {
            candidates.append(managerFix)
        }
        if let point = recorder.liveJourney.latestFix,
           (-90...90).contains(point.latitude),
           (-180...180).contains(point.longitude) {
            candidates.append(CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude),
                altitude: 0, horizontalAccuracy: 25, verticalAccuracy: -1, timestamp: point.timestamp
            ))
        }
        return candidates.max(by: { $0.timestamp < $1.timestamp })
    }

    func requestImmediateLocationIfMissing(timeout: TimeInterval = 3.5) async -> CLLocation? {
        if let existing = latestAvailableLocation { return existing }
        guard !isDemo, !isSuspended, recorder.active != nil, distanceEnabled,
              let location, location.authorizationStatus.permitsLocation else { return nil }
        if stoppedFixRequest == nil {
            let request = CLLocationManager()
            request.desiredAccuracy = kCLLocationAccuracyHundredMeters
            request.allowsBackgroundLocationUpdates = true
            request.delegate = self
            stoppedFixRequest = request
        }
        stoppedFixRequest?.requestLocation()
        let deadline = Date().addingTimeInterval(max(0.2, timeout))
        while Date() < deadline {
            try? await Task.sleep(for: .milliseconds(200))
            if let found = latestAvailableLocation { return found }
        }
        return latestAvailableLocation
    }

    private var activeUsesDongle: Bool {
        guard let active = recorder.active, let car = active.vehicleID else { return false }
        return active.context?.usesDongle ?? dongleVehicles.contains(car)
    }

    var dongleStatusLabel: String? {
        guard activeUsesDongle, let car = active?.vehicleID else { return nil }
        if isDemo { return "Simulated adapter connected" }
        if let id = adapter.connectedID, adapter.bindings[id]?.vehicles.contains(car) == true { return "Adapter connected" }
        return adapter.bindings.values.contains { $0.vehicles.contains(car) } ? "Adapter disconnected" : "No adapter paired"
    }

    func resume() {
        isSuspended = false
        refresh()
    }

    func suspend() {
        isSuspended = true
        adapter.stopAll()
        syncLocation()
        syncDemoSampling()
    }

    func refresh() {
        if let location { updateLocationAuthorization(location) }
        syncLocation()
        syncAdapter()
        syncDemoSampling()
    }

    func setDistanceEnabled(_ enabled: Bool) {
        guard distanceEnabled != enabled else { return }
        if isDemo { DemoDrive.advance(into: &recorder, through: Date(), locationEnabled: distanceEnabled) }
        distanceEnabled = enabled
        defaults.set(enabled, forKey: "distance")
        if !enabled, recorder.active != nil { recorder.lostLocation(at: .now); update() }
        if isDemo, enabled, recorder.active != nil {
            DemoDrive.sample(into: &recorder, at: Date(), locationEnabled: true)
            update()
        }
        if enabled { requestLocationAccess() }
        syncLocation()
        syncDemoSampling()
    }

    func requestLocationAccess() {
        guard distanceEnabled, location?.authorizationStatus == .notDetermined else { return }
        location?.requestWhenInUseAuthorization()
    }

    func setSaveRoute(_ enabled: Bool) {
        if isDemo { DemoDrive.advance(into: &recorder, through: Date(), locationEnabled: distanceEnabled) }
        recorder.storeRoute = enabled
        saveRoute = enabled
        update()
    }

    func useNext(vehicleID: UUID?) { recorder.useNext(vehicleID); update() }

    func start(vehicleID: UUID? = nil, context: RecordingContext? = nil) {
        guard !isSuspended, recorder.active == nil else { return }
        if locationMessage != nil { locationMessage = nil }
        let date = Date()
        let car = vehicleID ?? recorder.nextVehicleID
        recorder.start(at: date, chosen: car, context: context ?? contextForDrive?(car, date))
        if isDemo { DemoDrive.sample(into: &recorder, at: date, locationEnabled: distanceEnabled) }
        update()
        requestLocationAccess()
        syncLocation()
        if let active = recorder.active, let current = latestAvailableLocation {
            onObservedLocation?(active, current)
        }
        syncAdapter()
        syncDemoSampling()
    }

    func end() {
        guard recorder.active != nil else { return }
        let date = Date()
        if isDemo { DemoDrive.advance(into: &recorder, through: date, locationEnabled: distanceEnabled) }
        recorder.finish(at: date)
        update()
        syncLocation()
        syncAdapter()
        syncDemoSampling()
    }

    func acknowledge(_ id: UUID) { recorder.acknowledge(id); update() }

    func replayDemo(vehicleID: UUID, interrupted: Bool = false) {
        replay(interrupted ? .interrupted : .supported, vehicleID: vehicleID)
    }

    func replay(_ trace: DriveTrace, vehicleID: UUID) {
        guard isDemo, recorder.active == nil else { return }
        let end = Date()
        trace.replay(into: &recorder, vehicleID: vehicleID, ending: end,
                     context: contextForDrive?(vehicleID, end.addingTimeInterval(-120)))
        update()
    }

    private func syncDemoSampling() {
        guard isDemo, !isSuspended, let drive = recorder.active,
              distanceEnabled || drive.context?.usesDongle == true || drive.vehicleID == nil else {
            demoSampling?.cancel()
            demoSampling = nil
            return
        }
        guard demoSampling == nil else { return }
        demoSampling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2), tolerance: .milliseconds(200)) }
                catch { return }
                guard let self, self.recorder.active != nil else { return }
                DemoDrive.advance(into: &self.recorder, through: Date(), locationEnabled: self.distanceEnabled)
                self.measured()
            }
        }
    }

    private func scheduleQualityCheck() {
        guard let drive = recorder.active else {
            qualityCheck?.cancel()
            qualityCheck = nil
            qualityCheckAt = nil
            return
        }
        let now = Date()
        guard !isDemo else { return }
        let estimatingIdle = drive.isEstimatingIdle(at: now)
        if estimatingIdle { refreshStoppedFixIfNeeded(at: now) }
        let idleRefresh = estimatingIdle ? now.addingTimeInterval(5) : nil
        guard let next = [idleRefresh, drive.nextQualityChange(after: now)].compactMap({ $0 }).min() else { return }
        if let scheduled = qualityCheckAt, scheduled <= next { return }
        qualityCheck?.cancel()
        qualityCheckAt = next
        qualityCheck = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(next.timeIntervalSince(now))) }
            catch { return }
            guard let self else { return }
            self.qualityCheck = nil
            self.qualityCheckAt = nil
            // No measurement or journal changes while a sensor is silent.
            self.update(persist: false)
        }
    }

    private func measured() {
        // GPS and OBD arrive independently. Coalesce their journal writes, especially
        // when the user has opted into saving a long route. Controls and backgrounding flush immediately.
        if pendingJournalWrite == nil {
            pendingJournalWrite = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(3)) }
                catch { return }
                self?.persistJournal()
            }
        }
        update(persist: false)
    }

    private func persistJournal() {
        pendingJournalWrite?.cancel()
        pendingJournalWrite = nil
        do {
            try FileManager.default.createDirectory(at: journal.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(recorder)
            try data.write(to: journal, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            if storageMessage != nil { storageMessage = nil }
        } catch { storageMessage = "Recording could not be saved locally. " + error.localizedDescription }
    }

    private func update(persist: Bool = true) {
        if persist { persistJournal() }
        active = recorder.active?.displayReadings
        if completed.map(\.id) != recorder.completed.map(\.id) { completed = recorder.completed }
        if nextVehicleID != recorder.nextVehicleID { nextVehicleID = recorder.nextVehicleID }
        scheduleQualityCheck()
    }

    private func acceptsMeasurements(from id: UUID) -> Bool {
        guard !isSuspended, let car = recorder.active?.vehicleID, activeUsesDongle else { return false }
        return adapter.bindings[id]?.vehicles.contains(car) == true
    }

    private func syncAdapter() {
        let car = activeUsesDongle ? recorder.active?.vehicleID : nil
        adapter.setDriveVehicle(isSuspended ? nil : car)
    }

    private func syncLocation() {
        guard let location else { return }
        let capture = !isSuspended && recorder.active != nil && distanceEnabled && location.authorizationStatus.permitsLocation
        guard capture != capturingLocation else { return }
        capturingLocation = capture
        if capture {
            location.allowsBackgroundLocationUpdates = true
            location.startUpdatingLocation()
        } else {
            location.stopUpdatingLocation()
            location.allowsBackgroundLocationUpdates = false
            stoppedFixRequest?.stopUpdatingLocation()
            stoppedFixRequest?.delegate = nil
            stoppedFixRequest = nil
            lastStoppedFixRequest = nil
        }
    }

    private func refreshStoppedFixIfNeeded(at now: Date) {
        // iOS can thin standard location updates when the car stays still. Ask for a
        // fresh fix before our stationary evidence expires. The normal stream keeps running.
        guard capturingLocation, let lastFix = recorder.liveJourney.latestFix?.timestamp,
              now.timeIntervalSince(lastFix) >= 40,
              now.timeIntervalSince(lastStoppedFixRequest ?? .distantPast) >= 20 else { return }
        if stoppedFixRequest == nil {
            let request = CLLocationManager()
            request.desiredAccuracy = kCLLocationAccuracyBest
            request.allowsBackgroundLocationUpdates = true
            request.delegate = self
            stoppedFixRequest = request
        }
        lastStoppedFixRequest = now
        stoppedFixRequest?.requestLocation()
    }

    private func updateLocationAuthorization(_ manager: CLLocationManager) {
        let next = manager.authorizationStatus
        let lostAccess = locationStatus.permitsLocation && !next.permitsLocation
        if next != locationStatus { locationStatus = next }
        let fullAccuracy = manager.accuracyAuthorization == .fullAccuracy
        if precise != fullAccuracy { precise = fullAccuracy }
        if lostAccess, distanceEnabled, recorder.active != nil {
            recorder.lostLocation(at: .now)
            update()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === location else { return }
        updateLocationAuthorization(manager)
        syncLocation()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === location else { return }
        locationMessage = error.localizedDescription
        if capturingLocation, !isSuspended,
           let drive = recorder.active, drive.locationIsStale(at: .now), !drive.distanceIncomplete {
            recorder.lostLocation(at: .now)
            update()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === location || manager === stoppedFixRequest else { return }
        if manager === location { updateLocationAuthorization(manager) }
        guard !isSuspended, recorder.active != nil, distanceEnabled, locationStatus.permitsLocation else { return }
        let now = Date()
        var accepted = false
        for fix in locations.sorted(by: { $0.timestamp < $1.timestamp }) {
            if (-90...90).contains(fix.coordinate.latitude),
               (-180...180).contains(fix.coordinate.longitude),
               (0...1_000).contains(fix.horizontalAccuracy),
               let drive = recorder.active {
                onObservedLocation?(drive, fix)
            }
            let point = TrackPoint(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude, timestamp: fix.timestamp)
            if recorder.ingest(point, accuracy: fix.horizontalAccuracy, speed: fix.speed, received: now) {
                accepted = true
                if let drive = recorder.active { onAcceptedFix?(drive, fix) }
            }
        }
        if accepted {
            if locationMessage != nil { locationMessage = nil }
            measured()
        }
    }
}
