import AVFoundation
import CoreLocation
import MapKit
import ActivityKit
import Foundation
import SwiftUI
import Combine
import UIKit
import FuelCore
import FuelReports
import FuelTracking
import FuelIntegrations

struct DashboardReportRequest: Identifiable {
    let id = UUID()
    let day: Date
    let period: ReportPeriod
}

struct PresentedDrive: Identifiable {
    let id: UUID
}

@MainActor
final class FuelRuntime: ObservableObject {
    static let shared = FuelRuntime()
    let real: GarageStore
    private static var testDirectory: URL? {
        #if DEBUG
        if let value = ProcessInfo.processInfo.environment["FUELTRAX_TEST_GARAGE"], let id = UUID(uuidString: value) {
            return URL.applicationSupportDirectory.appending(path: "UITests/" + id.uuidString)
        }
        #endif
        return nil
    }
    static func testScopedPreferenceKey(_ key: String) -> String {
        testDirectory.map { key + ".UITests." + $0.lastPathComponent } ?? key
    }
    private static func unassignedTodayKey(demo: Bool) -> String {
        testScopedPreferenceKey("FuelTrax.todayUnassigned." + (demo ? "demo" : "real"))
    }

    lazy var examples = GarageStore(demo: true, directory: FuelRuntime.testDirectory)
    let onboarding: OnboardingState
    var realTracker: TrackingController { .shared }
    var tracker: TrackingController { demo ? .demo : .shared }
    var store: GarageStore { demo ? examples : real }
    var drivingVehicleID: UUID? {
        let cars = store.activeVehicles
        if let selected = tracker.nextVehicleID, cars.contains(where: { $0.id == selected }) { return selected }
        return cars.count == 1 ? cars.first?.id : nil
    }
    var todaySelectedVehicleID: UUID? {
        if todayUsesUnassigned { return nil }
        if let filter, store.activeVehicles.contains(where: { $0.id == filter }) { return filter }
        if let selected = drivingVehicleID { return selected }
        let latestCar = store.trips.first { trip in
            store.activeVehicles.contains { $0.id == trip.vehicleID }
        }?.vehicleID
        return latestCar ?? store.activeVehicles.first?.id
    }
    @Published private(set) var todayUsesUnassigned = false

    func selectTodayVehicle(_ id: UUID?) {
        todayUsesUnassigned = id == nil
        UserDefaults.standard.set(todayUsesUnassigned, forKey: Self.unassignedTodayKey(demo: demo))
        filter = id
        tracker.useNext(vehicleID: id)
        drivingCondition = .dynamic
        towWeightKG = nil
    }

    func resetTodayVehicleSelection() {
        todayUsesUnassigned = false
        UserDefaults.standard.removeObject(forKey: Self.unassignedTodayKey(demo: demo))
        filter = nil
        tracker.useNext(vehicleID: nil)
    }

    @Published var drivingCondition: DrivingCondition = .dynamic
    @Published var drivingEnvironment: DrivingEnvironment = .automatic
    @Published var towWeightKG: Double?

    func startDriving(fromToday: Bool = false) {
        guard tracker.active == nil else { return }
        let id = fromToday ? todaySelectedVehicleID : drivingVehicleID
        if drivingCondition == .towing {
            guard let weight = towWeightKG, weight > 0,
                  let capacity = store.vehicle(id)?.ratedTowCapacityKG,
                  weight <= capacity else { return }
        }
        if let saved = tracker.nextVehicleID, !store.activeVehicles.contains(where: { $0.id == saved }) {
            tracker.useNext(vehicleID: nil)
        }
        let date = Date()
        let vehicle = store.vehicle(id)
        let condition = drivingCondition
        let context = RecordingContext(vehicleName: vehicle?.name, fuelType: vehicle?.fuelType,
                                       usesDongle: vehicle?.mode == .dongle,
                                       average: vehicle?.average(for: condition, at: date),
                                       price: id.flatMap { store.price(for: $0, at: date) },
                                       isHybrid: vehicle?.usesHybridPowertrain == true, drivingCondition: condition,
                                       drivingEnvironment: (condition == .dynamic || condition == .towing) ? drivingEnvironment : nil,
                                       cityAverage: vehicle?.cityAverage, highwayAverage: vehicle?.highwayAverage,
                                       towWeightKG: condition == .towing ? towWeightKG : nil)
        tracker.start(vehicleID: id, context: context)
        if !demo, tracker.active != nil, UIApplication.shared.applicationState == .active {
            Task { await DriveAlerts.shared.requestFuelStopPermission() }
        }
        drivingCondition = .dynamic
        drivingEnvironment = .automatic
        towWeightKG = nil
    }
    @Published private(set) var demo = false
    @Published var recommendationPicker: UUID?
    @Published var fuelStopSheet: FuelStopSuggestion?
    @Published private(set) var activeFuelStop: FuelStopSuggestion?
    @Published var deferredFillUpPrompt: DeferredFillUp?
    @Published private(set) var deferredFillUps: [DeferredFillUp] = [] {
        didSet {
            if !deferredFillUps.isEmpty, let data = try? JSONEncoder().encode(deferredFillUps) {
                UserDefaults.standard.set(data, forKey: deferredFillUpsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: deferredFillUpsKey)
            }
        }
    }
    static let fuelStopReconnectWindow: TimeInterval = 10 * 60
    static let fuelStopStationRadiusMetres: CLLocationDistance = 1_000

    private let fuelStopKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.pendingFuelStop")
    private let carPlayDisconnectRecordKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.carPlayDisconnectRecord")
    private let activeDriveLocationKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.activeDriveLocation")
    private let deferredFillUpsKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.deferredFillUps")
    private let carPlayConnectedKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.carPlayConnected")
    var approvedBannerDuration: TimeInterval = 3.5
    var stationFinder: ((CLLocation) async throws -> NearbyFuelStation?)?
    var stationPriceLookup: ((String, Double, Double, Date, String) async -> [StationPumpPrices.Quote])?
    var currentLocationProvider: (() -> CLLocation?)?
    private var approvedClearTask: Task<Void, Never>?
    private var armedStationLookupTask: Task<NearbyFuelStation?, Never>?
    private var recommendationSelections: [UUID: UUID?] = [:]
    #if DEBUG
    @Published var showDebugCarPlayHUD = false
    @Published var isCarPlayFillUpDemoMode = false
    private var debugStopCounter = 0
    #endif
    private var lastObservedFix: (driveID: UUID, fix: CLLocation)?
    private var pendingSearch: MKLocalSearch?
    private var observedSystemCarPlay = false
    var isCarPlayConnected: Bool {
        get { UserDefaults.standard.bool(forKey: carPlayConnectedKey) }
        set { UserDefaults.standard.set(newValue, forKey: carPlayConnectedKey) }
    }
    private var persistedDriveLocation: PersistedDriveLocation? {
        didSet {
            if let loc = persistedDriveLocation, let data = try? JSONEncoder().encode(loc) {
                UserDefaults.standard.set(data, forKey: activeDriveLocationKey)
            } else {
                UserDefaults.standard.removeObject(forKey: activeDriveLocationKey)
            }
        }
    }
    private(set) var carPlayDisconnectRecord: CarPlayDisconnectRecord? {
        didSet {
            if let record = carPlayDisconnectRecord, let data = try? JSONEncoder().encode(record) {
                UserDefaults.standard.set(data, forKey: carPlayDisconnectRecordKey)
            } else {
                UserDefaults.standard.removeObject(forKey: carPlayDisconnectRecordKey)
            }
        }
    }
    private var pendingFuelStop: FuelStopSuggestion? {
        didSet {
            activeFuelStop = pendingFuelStop
            if let stop = pendingFuelStop, let data = try? JSONEncoder().encode(stop) {
                UserDefaults.standard.set(data, forKey: fuelStopKey)
            } else { UserDefaults.standard.removeObject(forKey: fuelStopKey) }
        }
    }
    enum HistorySection: String, CaseIterable, Identifiable {
        case feed = "Feed"
        case splits = "Splits"
        case history = "History"
        // Archived Socials sections (kept for future re-enabling; hidden from UI)
        case socials = "Socials"
        case shareDrive = "ShareDrive"
        var id: Self { self }

        static let activeTabs: [HistorySection] = [.feed, .splits, .history]
    }

    @Published var tab = 0
    @Published var historySection: HistorySection = .feed
    @Published var filter: UUID?
    @Published var tripsFilter: UUID?
    @Published var dashboardDay = Date()
    private var historicalDay = false
    @Published private(set) var dashboardReport: DashboardReportRequest?
    @Published var tripPath: [UUID] = []
    @Published var presentedDrive: PresentedDrive?
    @Published private(set) var activeStationNavigation: StationNavigationPrompt?

    func updateStationNavigation(_ prompt: StationNavigationPrompt?) {
        guard activeStationNavigation != prompt else { return }
        activeStationNavigation = prompt
        Task { await publish() }
    }

    func startFromToday() {
        guard tracker.active == nil else { return }
        tracker.useNext(vehicleID: todaySelectedVehicleID)
        startDriving(fromToday: true)
        guard let id = tracker.active?.id else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        openDrivingMode(id)
    }

    func openDrivingMode(_ id: UUID) {
        guard tracker.active?.id == id, presentedDrive?.id != id else { return }
        presentedDrive = PresentedDrive(id: id)
    }

    func stopFromDrivingMode(_ id: UUID) {
        guard tracker.active?.id == id else { return }
        tracker.end()
        if tracker.active == nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
    private var subscriptions = Set<AnyCancellable>()
    private var observers = Set<Bool>()
    private var updateTask: Task<Void, Never>?
    private var dailySnapshots: [Bool: FuelDisplaySnapshot] = [:]

    private init() {
        real = GarageStore(demo: false, directory: Self.testDirectory)
        let controller = TrackingController.shared
        onboarding = OnboardingState(garage: real, recoveringDrive: controller.active != nil || !controller.completed.isEmpty)
        demo = ProcessInfo.processInfo.arguments.contains("-FuelTraxDemo")
            || (Self.testDirectory == nil && UserDefaults.standard.bool(forKey: "demoGarage"))
        if let data = UserDefaults.standard.data(forKey: fuelStopKey) {
            pendingFuelStop = try? JSONDecoder().decode(FuelStopSuggestion.self, from: data)
            activeFuelStop = pendingFuelStop
        }
        if let data = UserDefaults.standard.data(forKey: carPlayDisconnectRecordKey) {
            carPlayDisconnectRecord = try? JSONDecoder().decode(CarPlayDisconnectRecord.self, from: data)
        }
        if let data = UserDefaults.standard.data(forKey: activeDriveLocationKey) {
            persistedDriveLocation = try? JSONDecoder().decode(PersistedDriveLocation.self, from: data)
        }
        if let data = UserDefaults.standard.data(forKey: deferredFillUpsKey) {
            deferredFillUps = (try? JSONDecoder().decode([DeferredFillUp].self, from: data)) ?? []
        }
        controller.onObservedLocation = { [weak self] drive, fix in self?.recordDriveLocation(drive, fix: fix) }
        controller.onAcceptedFix = { [weak self] drive, fix in self?.recordDriveLocation(drive, fix: fix) }
        observe(real, .shared)
        if realTracker.active != nil { demo = false }
        else if TrackingController.demo.active != nil { demo = true }
        todayUsesUnassigned = UserDefaults.standard.bool(forKey: Self.unassignedTodayKey(demo: demo))
        if demo { realTracker.suspend(); observe(examples, .demo) }
        _ = DriveAlerts.shared
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged).sink { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }.store(in: &subscriptions)
        observedSystemCarPlay = Self.isSystemCarPlayActive()
        if observedSystemCarPlay { isCarPlayConnected = true }
        for name in [AVAudioSession.routeChangeNotification,
                     UIScreen.didConnectNotification,
                     UIScreen.didDisconnectNotification] {
            NotificationCenter.default.publisher(for: name).sink { [weak self] _ in
                Task { @MainActor in self?.syncSystemCarPlayState() }
            }.store(in: &subscriptions)
        }
        Task { await DriveAlerts.shared.refresh(); self.refresh() }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-FuelTraxCarPlayFillUpDemo") {
            configureCarPlayFillUpDemoSession()
        }
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-FuelTraxTab"), idx + 1 < args.count,
           let requestedTab = Int(args[idx + 1]), (0...3).contains(requestedTab) {
            tab = requestedTab
        }
        if let idx = args.firstIndex(of: "-FuelTraxHistory"), idx + 1 < args.count {
            let requested = args[idx + 1].lowercased()
            if requested == "history" || requested == "reports" || requested == "trips" {
                historySection = .history
            } else if requested == "socials" {
                historySection = .socials
            } else if requested == "sharedrive" {
                historySection = .shareDrive
            } else if requested == "feed" {
                historySection = .feed
            }
        }
        #endif
    }
    func openDashboardReport(period: ReportPeriod = .week) {
        dashboardReport = DashboardReportRequest(day: dashboardDay, period: period)
        historySection = .history
        tab = 2
    }

    func switchGarage(demo newValue: Bool) {
        dashboardReport = nil
        guard demo != newValue, tracker.active == nil else { return }
        drivingCondition = .dynamic
        towWeightKG = nil
        tracker.suspend()
        demo = newValue; tracker.resume(); UserDefaults.standard.set(newValue, forKey: Self.testScopedPreferenceKey("demoGarage"))
        todayUsesUnassigned = UserDefaults.standard.bool(forKey: Self.unassignedTodayKey(demo: demo))
        filter = nil; tripsFilter = nil; tripPath = []; tab = 0; showToday()
        observe(store, tracker); refresh()
    }
    private func observe(_ store: GarageStore, _ controller: TrackingController) {
        guard observers.insert(store.isDemo).inserted else { return }
        controller.configureDriveContext { [weak store, weak controller] id, date in
            let ctx = Self.context(for: id, at: date, in: store)
            if let fuel = ctx.fuelType {
                Task { @MainActor in controller?.adapter.activeFuelType = fuel }
            }
            return ctx
        }
        controller.setDongleVehicles(Set(store.activeVehicles.filter { $0.mode == .dongle }.map(\.id)))
        controller.adapter.setCustomProfilesEnabled(true)
        store.didChange = { [weak self, weak store, weak controller] in
            guard let store else { return }
            controller?.setDongleVehicles(Set(store.activeVehicles.filter { $0.mode == .dongle }.map(\.id)))
            DriveAlerts.shared.rebuild(store)
            self?.invalidateSnapshot(forDemo: store.isDemo)
        }
        controller.$nextVehicleID.removeDuplicates().sink { [weak self, weak store] _ in
            if let store { self?.invalidateSnapshot(forDemo: store.isDemo) }
        }.store(in: &subscriptions)
        controller.$completed.sink { [weak self, weak store, weak controller] values in
            Task { @MainActor in
                guard let self, let store, let controller else { return }
                for value in values where controller.completed.contains(where: { $0.id == value.id }) {
                    self.finish(value, store: store, controller: controller)
                }
            }
        }.store(in: &subscriptions)
        controller.$active.map { $0?.id }.removeDuplicates().sink { [weak store] _ in
            Task { @MainActor in if let store { DriveAlerts.shared.rebuild(store) } }
        }.store(in: &subscriptions)
        controller.$active.sink { [weak self, weak store] activeDrive in
            guard let self else { return }
            if store?.isDemo == false && activeDrive == nil {
                self.clearActiveDriveFuelStopTracking()
            }
            if self.demo == store?.isDemo { self.scheduleSnapshot() }
        }.store(in: &subscriptions)
    }
    private static func context(for id: UUID?, at date: Date, in garage: GarageStore?) -> RecordingContext {
        let vehicle = garage?.vehicle(id)
        return RecordingContext(vehicleName: vehicle?.name, fuelType: vehicle?.fuelType, usesDongle: vehicle?.mode == .dongle,
                                average: vehicle?.average(at: date), price: id.flatMap { garage?.price(for: $0, at: date) },
                                isHybrid: vehicle?.usesHybridPowertrain == true)
    }

    func activeTrip(at date: Date = .now) -> Trip? {
        guard let active = tracker.active else { return nil }
        return active.trip(at: date)
    }

    private func finish(_ value: RecordingResult, store: GarageStore, controller: TrackingController) {
        var newTrip: Trip?
        if !store.trips.contains(where: { $0.id == value.id }) {
            let legacyContext = value.context == nil ? Self.context(for: value.vehicleID, at: value.startedAt, in: store) : nil
            let trip = value.trip(legacyContext: legacyContext)
            guard store.save(trip) else { return }
            newTrip = trip
        }
        // Recover a termination after SwiftData saved but before the recorder acknowledged.
        UserDefaults.standard.set(value.id.uuidString, forKey: pendingReceiptKey(demo: store.isDemo))
        controller.acknowledge(value.id)
        if let newTrip { DriveAlerts.shared.saved(newTrip, in: store) }
        if !store.isDemo {
            if pendingFuelStop?.driveID == value.id {
                approvedClearTask?.cancel()
                pendingFuelStop = nil
                fuelStopSheet = nil
                DriveAlerts.shared.removeFuelStop(value.id)
            }
            if carPlayDisconnectRecord?.driveID == value.id {
                armedStationLookupTask?.cancel()
                carPlayDisconnectRecord = nil
            }
            if persistedDriveLocation?.driveID == value.id { persistedDriveLocation = nil }
            if lastObservedFix?.driveID == value.id { lastObservedFix = nil }
            presentOrNotifyDeferredFillUpAfterDrive(driveID: value.id)
        }
        if store.isDemo == demo { openPendingReceipt() }
    }

    private func pendingReceiptKey(demo: Bool) -> String {
        Self.testScopedPreferenceKey(demo ? "pendingDemoReceipt" : "pendingDriveReceipt")
    }

    private func openPendingReceipt() {
        guard UIApplication.shared.applicationState == .active, tracker.active == nil else { return }
        let key = pendingReceiptKey(demo: demo)
        guard let value = UserDefaults.standard.string(forKey: key) else { return }
        if let id = UUID(uuidString: value), store.trips.contains(where: { $0.id == id }) {
            receipt(id)
        }
        UserDefaults.standard.removeObject(forKey: key)
    }
    func receipt(_ id: UUID) {
        if presentedDrive?.id == id { presentedDrive = nil }
        historySection = .history
        tab = 2
        tripPath = [id]
    }
    func open(_ url: URL) {
        guard url.scheme == "fueltrax" else { return }
        if SocialStore.shared.handleDeepLink(url) {
            historySection = .feed
            tab = 2
            return
        }
        let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if url.host == "fill-stop" {
            if let stop = pendingFuelStop, stop.phase != .approved, stop.id.uuidString == url.lastPathComponent, !demo {
                let mode = params.first { $0.name == "mode" }?.value
                if mode == "enter" {
                    beginEnteringFuelStopOnPhone(stop.id)
                } else {
                    fuelStopSheet = pendingFuelStop
                }
            }
        } else if url.host == "deferred-fill", let id = UUID(uuidString: url.lastPathComponent) {
            if demo { switchGarage(demo: false) }
            if let deferred = deferredFillUps.first(where: { $0.id == id }) {
                deferredFillUpPrompt = deferred
            }
        } else if url.host == "start-recommendation", let id = UUID(uuidString: url.lastPathComponent),
           recommendation(id) != nil {
            tab = 0
            recommendationPicker = id
        } else if url.host == "drive", let id = UUID(uuidString: url.lastPathComponent) {
            let expectedGarage = params.first { $0.name == "demo" }?.value
            guard expectedGarage == (demo ? "1" : "0") else { return }
            openDrivingMode(id)
        } else if url.host == "trip", let id = UUID(uuidString: url.lastPathComponent) {
            if !store.trips.contains(where: { $0.id == id }), real.trips.contains(where: { $0.id == id }) { switchGarage(demo: false) }
            receipt(id)
        } else if url.host == "today" {
            if params.contains(where: { $0.name == "day" }) && demo { switchGarage(demo: false) }
            filter = params.first { $0.name == "vehicle" }?.value.flatMap(UUID.init(uuidString:))
            dashboardDay = params.first { $0.name == "day" }?.value.flatMap(Double.init).map(Date.init(timeIntervalSince1970:)) ?? Date()
            historicalDay = !Calendar.current.isDateInToday(dashboardDay)
            tab = 0
        }
        #if DEBUG
        if url.host == "debug-carplay-demo" {
            handleDebugCarPlayDemoURL(params: params)
        }
        #endif
    }
    func showToday() { historicalDay = false; dashboardDay = Date() }
    func refresh() {
        openPendingReceipt()
        openPendingDeferredFillUpIfNeeded()
        if !historicalDay { dashboardDay = Date() }
        DriveAlerts.shared.rebuild(real)
        scheduleSnapshot()
    }
    func scheduleSnapshot() {
        // A fixed deadline lets continuous GPS/OBD events publish the latest state without starvation.
        guard updateTask == nil else { return }
        updateTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            self?.updateTask = nil
            await self?.publish()
        }
    }

    private func invalidateSnapshot(forDemo isDemo: Bool) {
        dailySnapshots.removeValue(forKey: isDemo)
        if demo == isDemo { scheduleSnapshot() }
    }

    private func dailySnapshot(at now: Date) -> FuelDisplaySnapshot {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now)
        if let saved = dailySnapshots[demo], saved.day == day { return saved }

        let empty = FuelDisplayTotals(missingPrice: 0, partialTrips: 0)
        var household = empty
        var byVehicle = [UUID: FuelDisplayTotals]()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: day) ?? .distantFuture
        // GarageStore sorts newest first. Older history never needs to be visited.
        for trip in store.trips {
            if trip.start < day { break }
            if trip.start >= tomorrow { continue }
            household.add(trip)
            if let id = trip.vehicleID { byVehicle[id, default: empty].add(trip) }
        }
        let vehicles = store.vehicles.compactMap { vehicle -> FuelDisplayVehicle? in
            guard !vehicle.archived || byVehicle[vehicle.id] != nil else { return nil }
            return FuelDisplayVehicle(id: vehicle.id, name: vehicle.name, totals: byVehicle[vehicle.id] ?? empty,
                                      appearance: vehicle.appearance)
        }
        let lastTrip = store.trips.first.map { trip in
            (store.vehicle(trip.vehicleID)?.name ?? "Needs Vehicle") + " · " + (trip.cost.map(FuelFormat.money) ?? "Cost unavailable")
        }
        let snapshot = FuelDisplaySnapshot(day: day, updated: now, vehicles: vehicles, household: household,
                                           active: nil, lastTrip: lastTrip, isDemo: demo, drivingVehicleID: drivingVehicleID)
        dailySnapshots[demo] = snapshot
        return snapshot
    }

    func publish() async {
        // A Lock Screen stop can finish its background execution as soon as this returns.
        for drive in tracker.completed { finish(drive, store: store, controller: tracker) }
        updateTask?.cancel()
        updateTask = nil
        let now = Date()
        var snapshot = dailySnapshot(at: now)
        snapshot.updated = now
        snapshot.active = activeTrip(at: now).flatMap { trip -> FuelDisplayDrive? in
            guard let drive = tracker.active else { return nil }
            let status = trip.hasGap && !drive.hasGap && drive.statusLabel == "Recording" ? "Recording with a gap" : drive.statusLabel
            let vehicle = store.vehicle(drive.vehicleID)
            return FuelDisplayDrive(id: trip.id, vehicle: vehicle?.name ?? drive.context?.vehicleName ?? "Assign after drive",
                                    status: status, km: trip.km ?? 0, litres: trip.litres, cost: trip.cost,
                                    distanceKnown: trip.km != nil, startedAt: trip.start, fuelSource: trip.fuelSource,
                                    missingCostLabel: trip.activeMissingCostLabel, measuredAt: drive.latestMeasurementAt,
                                    appearance: vehicle?.appearance)
        }
        if !demo, let stop = pendingFuelStop, snapshot.active?.id == stop.driveID {
            let car = stop.vehicleID.flatMap { store.vehicle($0) }
            let fallbackCents = stop.vehicleID.flatMap { store.centsPerLitre(for: $0, at: stop.date) }
            let suggestedCents = stop.suggestedCentsPerLitre ?? fallbackCents
            let fuelLabel = stop.fuelType ?? car?.fuelType ?? "Fuel"
            snapshot.active?.fuelStopID = stop.id
            snapshot.active?.lastPumpPrice = fallbackCents ?? suggestedCents
            snapshot.active?.fuelStop = FuelStopPrompt(id: stop.id, phase: stop.phase, station: stop.station,
                                                       suggestedCentsPerLitre: suggestedCents, fuelType: fuelLabel)
        }
        if let nav = activeStationNavigation {
            snapshot.active?.navigation = nav
        }
        await DisplayBridge.shared.publish(snapshot)
        for activity in Activity<StartRecommendation>.activities where tracker.active != nil || activity.attributes.demo != demo || activity.attributes.expires <= Date() {
            if recommendationPicker == activity.attributes.session { recommendationPicker = nil }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

private extension FuelDisplayTotals {
    mutating func add(_ trip: Trip) {
        tripCount += 1
        if let amount = trip.cost { cost += amount } else { missingCost += 1 }
        if let distance = trip.km { km += distance } else { missingDistance += 1 }
        if trip.price == nil { missingPrice = (missingPrice ?? 0) + 1 }
        if trip.partial || trip.hasGap { partialTrips = (partialTrips ?? 0) + 1 }
    }
}

extension FuelRuntime {
    var carPlayAutoStartKey: String {
        Self.testScopedPreferenceKey("FuelTrax.carPlayAutoStart." + (demo ? "demo" : "real"))
    }

    /// Returns true only when this connection starts a new recording.
    @discardableResult
    func carPlayConnected(at now: Date = .now) throws -> Bool {
        isCarPlayConnected = true
        if tracker.active != nil {
            Task { await completeCarPlayReconnectIfNeeded(at: now) }
            return false
        }
        carPlayDisconnectRecord = nil
        guard demo || onboarding.step == .complete else { return false }
        if UserDefaults.standard.bool(forKey: carPlayAutoStartKey) {
            let cars = store.activeVehicles
            let ids = Set(cars.map(\.id))
            let lastUsed = store.trips.lazy.compactMap(\.vehicleID).first(where: ids.contains)
            if let car = lastUsed ?? (cars.count == 1 ? cars.first?.id : nil) {
                selectTodayVehicle(car)
                startDriving(fromToday: true)
                return tracker.active != nil
            }
        }
        try showStartRecommendation()
        return false
    }

    @discardableResult
    func handleCarPlayConnected(at now: Date = .now) async throws -> Bool {
        isCarPlayConnected = true
        if tracker.active != nil {
            await completeCarPlayReconnectIfNeeded(at: now)
            return false
        }
        carPlayDisconnectRecord = nil
        return try carPlayConnected(at: now)
    }

    func carPlayDisconnected(at now: Date = .now) async {
        isCarPlayConnected = false
        await clearStartRecommendations()
        recordCarPlayDisconnectDuringActiveDrive(at: now)
    }

    var recentRecommendationCars: [StartRecommendation.Car] {
        let cars = store.activeVehicles
        let available = Dictionary(uniqueKeysWithValues: cars.map { ($0.id, $0) })
        var recent: [StartRecommendation.Car] = []
        for id in store.trips.lazy.compactMap(\.vehicleID) + cars.map(\.id) {
            guard let car = available[id], !recent.contains(where: { $0.id == id }) else { continue }
            recent.append(.init(id: id, name: car.name))
            if recent.count == 3 { break }
        }
        return recent
    }

    func recommendation(_ id: UUID) -> Activity<StartRecommendation>? {
        guard tracker.active == nil else { return nil }
        return Activity<StartRecommendation>.activities.first {
            $0.attributes.session == id && $0.attributes.demo == demo && $0.attributes.expires > Date() && $0.activityState == .active
        }
    }

    func showStartRecommendation() throws {
        guard tracker.active == nil, demo || onboarding.step == .complete,
              ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if Activity<StartRecommendation>.activities.contains(where: { recommendation($0.attributes.session) != nil }) { return }
        let cars = recentRecommendationCars
        let attributes = StartRecommendation(session: UUID(), demo: demo, expires: Date().addingTimeInterval(30 * 60))
        _ = try Activity.request(attributes: attributes, content: ActivityContent(state: .init(recent: cars, selected: cars.first), staleDate: attributes.expires), pushType: nil)
    }

    func clearStartRecommendations() async {
        recommendationPicker = nil
        recommendationSelections.removeAll()
        for activity in Activity<StartRecommendation>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    func chooseRecommendationCar(_ car: Vehicle, session: UUID) async {
        guard let activity = recommendation(session), store.activeVehicles.contains(where: { $0.id == car.id }) else { return }
        recommendationSelections[session] = car.id
        var state = activity.content.state
        state.selected = .init(id: car.id, name: car.name)
        await activity.update(.init(state: state, staleDate: activity.attributes.expires))
    }

    func useRecommendation(_ session: UUID, action: RecommendationAction, vehicleID: UUID?) async {
        guard let activity = recommendation(session) else { return }
        let currentSelectedID = recommendationSelections[session] ?? activity.content.state.selected?.id
        switch action {
        case .dismiss:
            recommendationSelections.removeValue(forKey: session)
            await activity.end(nil, dismissalPolicy: .immediate)
        case .cycle:
            let cars = activity.content.state.recent.compactMap { candidate in store.activeVehicles.first { $0.id == candidate.id } }
            guard !cars.isEmpty else { return }
            let next = ((cars.firstIndex { $0.id == vehicleID } ?? -1) + 1) % cars.count
            await chooseRecommendationCar(cars[next], session: session)
        case .play:
            guard vehicleID == currentSelectedID,
                  vehicleID == nil || store.activeVehicles.contains(where: { $0.id == vehicleID }) else { return }
            recommendationSelections.removeValue(forKey: session)
            if todaySelectedVehicleID != vehicleID { selectTodayVehicle(vehicleID) }
            tracker.useNext(vehicleID: vehicleID)
            startDriving(fromToday: true)
            guard tracker.active != nil else { return }
            await publish()
            await DisplayBridge.shared.startActivityFromIntent()
        }
    }
}

struct NearbyFuelStation: Equatable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
}

private struct PersistedDriveLocation: Codable, Equatable {
    let driveID: UUID
    let latitude: Double
    let longitude: Double
    let horizontalAccuracy: Double
    let timestamp: Date

    var clLocation: CLLocation {
        CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                   altitude: 0, horizontalAccuracy: horizontalAccuracy, verticalAccuracy: -1,
                   timestamp: timestamp)
    }
}

struct CarPlayDisconnectRecord: Codable, Equatable {
    let id: UUID
    let driveID: UUID
    var vehicleID: UUID?
    let disconnectedAt: Date
    var latitude: Double?
    var longitude: Double?
    var station: String? = nil
    var stationLatitude: Double? = nil
    var stationLongitude: Double? = nil
}

struct FuelStopSuggestion: Identifiable, Codable, Equatable {
    let id: UUID
    let driveID: UUID
    var vehicleID: UUID?
    let date: Date
    let station: String
    var stationLatitude: Double? = nil
    var stationLongitude: Double? = nil
    var phase: FuelStopPhase = .suggested
    var suggestedCentsPerLitre: Double? = nil
    var fuelType: String? = nil
    var quotes: [StationPumpPrices.Quote] = []
}

struct DeferredFillUp: Identifiable, Codable, Equatable {
    let id: UUID
    let driveID: UUID
    var vehicleID: UUID?
    let date: Date
    let station: String
    var stationLatitude: Double? = nil
    var stationLongitude: Double? = nil
    var suggestedCentsPerLitre: Double? = nil
    var fuelType: String? = nil
    var quotes: [StationPumpPrices.Quote] = []
}

extension FuelRuntime {
    func observeAcceptedFixForFuelStop(_ drive: ActiveRecording, fix: CLLocation) {
        recordDriveLocation(drive, fix: fix)
    }

    private func clearActiveDriveFuelStopTracking() {
        pendingSearch?.cancel()
        pendingSearch = nil
        armedStationLookupTask?.cancel()
        armedStationLookupTask = nil
        carPlayDisconnectRecord = nil
        persistedDriveLocation = nil
        lastObservedFix = nil
    }

    private func recordDriveLocation(_ drive: ActiveRecording, fix: CLLocation) {
        guard !demo,
              (-90...90).contains(fix.coordinate.latitude),
              (-180...180).contains(fix.coordinate.longitude),
              (0...1_000).contains(fix.horizontalAccuracy) else { return }
        lastObservedFix = (drive.id, fix)
        persistedDriveLocation = PersistedDriveLocation(
            driveID: drive.id,
            latitude: fix.coordinate.latitude,
            longitude: fix.coordinate.longitude,
            horizontalAccuracy: fix.horizontalAccuracy,
            timestamp: fix.timestamp
        )
    }

    private func currentLocationForActiveDrive(_ driveID: UUID) -> CLLocation? {
        if let currentLocationProvider {
            return currentLocationProvider()
        }
        var candidates: [CLLocation] = []
        if let observed = lastObservedFix, observed.driveID == driveID {
            candidates.append(observed.fix)
        }
        if let persisted = persistedDriveLocation, persisted.driveID == driveID {
            candidates.append(persisted.clLocation)
        }
        if let live = realTracker.latestAvailableLocation {
            candidates.append(live)
        }
        return candidates.max(by: { $0.timestamp < $1.timestamp })
    }

    private static func isSystemCarPlayActive() -> Bool {
        let route = AVAudioSession.sharedInstance().currentRoute
        if route.outputs.contains(where: { $0.portType == .carAudio })
            || route.inputs.contains(where: { $0.portType == .carAudio }) {
            return true
        }
        return UIScreen.screens.count > 1
    }

    private func syncSystemCarPlayState() {
        guard !demo else { return }
        let connectedNow = Self.isSystemCarPlayActive()
        guard connectedNow != observedSystemCarPlay else { return }
        observedSystemCarPlay = connectedNow
        guard realTracker.active != nil else {
            isCarPlayConnected = connectedNow
            return
        }
        if !connectedNow {
            Task { await self.carPlayDisconnected() }
        } else {
            Task {
                _ = try? await self.handleCarPlayConnected()
                await self.publish()
            }
        }
    }

    private func defaultStationLookup(near fix: CLLocation) async throws -> NearbyFuelStation? {
        let radius = Self.fuelStopStationRadiusMetres

        // 1. Prefer the cached Victorian fuel station database (fast, works across CarPlay Wi-Fi handoffs,
        //    and includes stations Apple Maps POI search sometimes misses).
        if StationPumpPrices.isWithinVictoria(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude),
           let vicStations = try? await StationPumpPrices.nearbyStations(
               latitude: fix.coordinate.latitude,
               longitude: fix.coordinate.longitude,
               radiusMeters: radius,
               maxResults: 20
           ),
           let nearestVic = vicStations
               .filter({ $0.distanceMeters <= radius })
               .min(by: { $0.distanceMeters < $1.distanceMeters }) {
            return NearbyFuelStation(
                name: nearestVic.brand ?? nearestVic.name,
                latitude: nearestVic.latitude,
                longitude: nearestVic.longitude
            )
        }

        // 2. Fallback to Apple Maps gas station POI lookup (outside Victoria or if Vic board unavailable).
        let request = MKLocalPointsOfInterestRequest(center: fix.coordinate, radius: radius + 100)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.gasStation])
        let search = MKLocalSearch(request: request)
        pendingSearch = search
        let response: MKLocalSearch.Response
        do {
            response = try await search.start()
        } catch let error as MKError where error.code == .placemarkNotFound {
            return nil
        }
        let nearby: [(MKMapItem, CLLocation, CLLocationDistance)] = response.mapItems
            .filter { $0.pointOfInterestCategory == .gasStation }
            .compactMap { item in
                guard let loc = Self.mapItemLocation(item) else { return nil }
                return (item, loc, loc.distance(from: fix))
            }
            .filter { $0.2 <= radius }
        guard let best = nearby.min(by: { $0.2 < $1.2 }) else { return nil }
        return NearbyFuelStation(name: best.0.name ?? "Fuel station",
                                 latitude: best.1.coordinate.latitude,
                                 longitude: best.1.coordinate.longitude)
    }

    private static func mapItemLocation(_ item: MKMapItem) -> CLLocation? {
        if #available(iOS 26.0, *) {
            return item.location
        } else {
            return item.placemark.location
        }
    }

    private func lookupNearbyStation(near fix: CLLocation) async throws -> NearbyFuelStation? {
        let candidate: NearbyFuelStation?
        if let stationFinder {
            candidate = try await stationFinder(fix)
        } else {
            candidate = try await defaultStationLookup(near: fix)
        }
        guard let station = candidate else { return nil }
        let stationLocation = CLLocation(latitude: station.latitude, longitude: station.longitude)
        guard stationLocation.distance(from: fix) <= Self.fuelStopStationRadiusMetres else { return nil }
        return station
    }

    private func lookupQuotes(station: String, latitude: Double?, longitude: Double?, date: Date, fuel: String) async -> [StationPumpPrices.Quote] {
        guard let latitude, let longitude else { return [] }
        if let stationPriceLookup { return await stationPriceLookup(station, latitude, longitude, date, fuel) }
        return (try? await StationPumpPrices.lookup(name: station, latitude: latitude, longitude: longitude, date: date, fuel: fuel)) ?? []
    }

    private func enrichSuggestion(_ base: FuelStopSuggestion) async -> FuelStopSuggestion {
        var stop = base
        let carID = stop.vehicleID ?? (real.activeVehicles.count == 1 ? real.activeVehicles.first?.id : nil)
        stop.vehicleID = carID
        let car = carID.flatMap { real.vehicle($0) }
        let baseFuel = car?.fuelType ?? stop.fuelType ?? "Fuel"
        if stop.quotes.isEmpty {
            stop.quotes = await lookupQuotes(station: stop.station, latitude: stop.stationLatitude,
                                             longitude: stop.stationLongitude, date: stop.date, fuel: baseFuel)
        }
        if let preferred = StationPumpPrices.preferredQuote(from: stop.quotes, fuel: baseFuel) {
            stop.suggestedCentsPerLitre = stop.suggestedCentsPerLitre ?? preferred.cents
            stop.fuelType = preferred.grade
        } else {
            if stop.suggestedCentsPerLitre == nil, let carID {
                stop.suggestedCentsPerLitre = real.centsPerLitre(for: carID, at: stop.date)
            }
            stop.fuelType = stop.fuelType ?? baseFuel
        }
        return stop
    }

    private func recordCarPlayDisconnectDuringActiveDrive(at now: Date) {
        guard !demo, DriveAlerts.shared.fuelStops, !real.activeVehicles.isEmpty,
              let drive = realTracker.active else {
            armedStationLookupTask?.cancel()
            carPlayDisconnectRecord = nil
            return
        }
        // Avoid overwriting a fresh disconnect record if both AVAudioSession and Shortcuts fire within seconds.
        if let existing = carPlayDisconnectRecord,
           existing.driveID == drive.id,
           abs(now.timeIntervalSince(existing.disconnectedAt)) < 5 {
            return
        }
        let car = drive.vehicleID ?? (real.activeVehicles.count == 1 ? real.activeVehicles.first?.id : nil)
        let fix = currentLocationForActiveDrive(drive.id)
        let record = CarPlayDisconnectRecord(
            id: UUID(),
            driveID: drive.id,
            vehicleID: car,
            disconnectedAt: now,
            latitude: fix?.coordinate.latitude,
            longitude: fix?.coordinate.longitude
        )
        carPlayDisconnectRecord = record
        if let fix {
            startDisconnectStationPreLookup(for: record, fix: fix)
        }
    }

    private func startDisconnectStationPreLookup(for record: CarPlayDisconnectRecord, fix: CLLocation) {
        armedStationLookupTask?.cancel()
        let task = Task { @MainActor [weak self] () -> NearbyFuelStation? in
            guard let self else { return nil }
            guard let station = try? await self.lookupNearbyStation(near: fix),
                  !Task.isCancelled,
                  var current = self.carPlayDisconnectRecord,
                  current.id == record.id else { return nil }
            current.station = station.name
            current.stationLatitude = station.latitude
            current.stationLongitude = station.longitude
            self.carPlayDisconnectRecord = current
            return station
        }
        armedStationLookupTask = task
    }

    func completeCarPlayReconnectIfNeeded(at now: Date = .now) async {
        guard !demo, DriveAlerts.shared.fuelStops, !real.activeVehicles.isEmpty,
              let drive = realTracker.active,
              var record = carPlayDisconnectRecord else {
            carPlayDisconnectRecord = nil
            return
        }
        // Must still be the exact same running trip (trip was not stopped).
        guard record.driveID == drive.id else {
            armedStationLookupTask?.cancel()
            carPlayDisconnectRecord = nil
            return
        }
        // CarPlay must reconnect within 10 minutes of disconnecting.
        let elapsed = now.timeIntervalSince(record.disconnectedAt)
        guard elapsed >= 0, elapsed <= Self.fuelStopReconnectWindow else {
            armedStationLookupTask?.cancel()
            carPlayDisconnectRecord = nil
            return
        }

        if let inFlight = armedStationLookupTask {
            _ = await inFlight.value
            if let refreshed = carPlayDisconnectRecord, refreshed.id == record.id {
                record = refreshed
            }
        }
        guard carPlayDisconnectRecord?.id == record.id else { return }

        if let existing = pendingFuelStop, existing.driveID == drive.id, existing.phase != .approved {
            carPlayDisconnectRecord = nil
            return
        }

        let disconnectFix: CLLocation? = {
            guard let lat = record.latitude, let lng = record.longitude else { return nil }
            return CLLocation(latitude: lat, longitude: lng)
        }()
        var reconnectFix = currentLocationForActiveDrive(drive.id)
        if (reconnectFix == nil || abs(now.timeIntervalSince(reconnectFix!.timestamp)) > 45)
            && currentLocationProvider == nil {
            if let fresh = await realTracker.requestImmediateLocationIfMissing() {
                reconnectFix = fresh
            }
        }
        guard let primaryFix = reconnectFix ?? disconnectFix else {
            carPlayDisconnectRecord = nil
            return
        }

        var matchedStation: NearbyFuelStation?
        if let name = record.station, let sLat = record.stationLatitude, let sLng = record.stationLongitude {
            let stationLoc = CLLocation(latitude: sLat, longitude: sLng)
            if primaryFix.distance(from: stationLoc) <= Self.fuelStopStationRadiusMetres
                || (disconnectFix.map { $0.distance(from: stationLoc) <= Self.fuelStopStationRadiusMetres } ?? false) {
                matchedStation = NearbyFuelStation(name: name, latitude: sLat, longitude: sLng)
            }
        }
        if matchedStation == nil {
            matchedStation = try? await lookupNearbyStation(near: primaryFix)
        }
        // Retry once after 1.5s if Wireless CarPlay Wi-Fi handoff momentarily interrupted network lookup.
        if matchedStation == nil && stationFinder == nil {
            try? await Task.sleep(for: .milliseconds(1_500))
            if !Task.isCancelled {
                matchedStation = try? await lookupNearbyStation(near: primaryFix)
                if matchedStation == nil, let disconnectFix, disconnectFix.distance(from: primaryFix) > 25 {
                    matchedStation = try? await lookupNearbyStation(near: disconnectFix)
                }
            }
        }

        // Clear the disconnect record once evaluation completes.
        if carPlayDisconnectRecord?.id == record.id {
            carPlayDisconnectRecord = nil
        }

        guard !demo, realTracker.active?.id == drive.id, DriveAlerts.shared.fuelStops,
              now.timeIntervalSince(record.disconnectedAt) <= Self.fuelStopReconnectWindow,
              let resolvedStation = matchedStation else { return }

        let raw = FuelStopSuggestion(
            id: record.id,
            driveID: drive.id,
            vehicleID: record.vehicleID ?? drive.vehicleID,
            date: now,
            station: resolvedStation.name,
            stationLatitude: resolvedStation.latitude,
            stationLongitude: resolvedStation.longitude,
            phase: .suggested
        )
        let enriched = await enrichSuggestion(raw)
        guard realTracker.active?.id == drive.id else { return }
        offerFuelStop(enriched)
        await publish()
    }

    func offerFuelStop(_ stop: FuelStopSuggestion) {
        guard !demo, realTracker.active?.id == stop.driveID,
              pendingFuelStop?.id != stop.id || pendingFuelStop?.phase == .approved,
              !real.fills.contains(where: { $0.id == stop.id }) else { return }
        approvedClearTask?.cancel()
        if let old = pendingFuelStop { dismissFuelStop(old.id) }
        var resolved = stop
        let carID = resolved.vehicleID ?? (real.activeVehicles.count == 1 ? real.activeVehicles.first?.id : nil)
        resolved.vehicleID = carID
        if resolved.fuelType == nil {
            resolved.fuelType = carID.flatMap { real.vehicle($0)?.fuelType } ?? "Fuel"
        }
        if resolved.suggestedCentsPerLitre == nil, let carID {
            resolved.suggestedCentsPerLitre = real.centsPerLitre(for: carID, at: resolved.date)
        }
        pendingFuelStop = resolved
        DriveAlerts.shared.notifyFuelStop(resolved)
        scheduleSnapshot()
        if resolved.quotes.isEmpty, resolved.stationLatitude != nil, resolved.stationLongitude != nil {
            let id = resolved.id
            Task { @MainActor [weak self] in
                guard let self, let current = self.pendingFuelStop, current.id == id else { return }
                let updated = await self.enrichSuggestion(current)
                guard var latest = self.pendingFuelStop, latest.id == id else { return }
                latest.quotes = updated.quotes
                if latest.suggestedCentsPerLitre == nil { latest.suggestedCentsPerLitre = updated.suggestedCentsPerLitre }
                if let quoteGrade = StationPumpPrices.preferredQuote(from: updated.quotes, fuel: latest.fuelType ?? "Fuel")?.grade {
                    latest.fuelType = quoteGrade
                    latest.suggestedCentsPerLitre = updated.suggestedCentsPerLitre
                }
                self.pendingFuelStop = latest
                if self.fuelStopSheet?.id == id { self.fuelStopSheet = latest }
                self.scheduleSnapshot()
            }
        }
    }

    func beginEnteringFuelStopOnPhone(_ id: UUID) {
        guard !demo, var stop = pendingFuelStop, stop.id == id, stop.phase != .approved else { return }
        stop.phase = .enteringOnPhone
        pendingFuelStop = stop
        fuelStopSheet = stop
        scheduleSnapshot()
    }

    func cancelEnteringFuelStopOnPhone(_ id: UUID) {
        guard !demo, var stop = pendingFuelStop, stop.id == id, stop.phase == .enteringOnPhone else { return }
        stop.phase = .suggested
        pendingFuelStop = stop
        if fuelStopSheet?.id == id { fuelStopSheet = stop }
        scheduleSnapshot()
    }

    func selectFuelStopQuote(_ quote: StationPumpPrices.Quote, for id: UUID) {
        if var stop = pendingFuelStop, stop.id == id {
            stop.suggestedCentsPerLitre = quote.cents
            stop.fuelType = quote.grade
            pendingFuelStop = stop
            if fuelStopSheet?.id == id { fuelStopSheet = stop }
            scheduleSnapshot()
        }
        if var deferred = deferredFillUpPrompt, deferred.id == id {
            deferred.suggestedCentsPerLitre = quote.cents
            deferred.fuelType = quote.grade
            deferredFillUpPrompt = deferred
            if let idx = deferredFillUps.firstIndex(where: { $0.id == id }) {
                deferredFillUps[idx] = deferred
            }
        }
    }

    private func markFuelStopApproved(_ id: UUID) {
        guard var stop = pendingFuelStop, stop.id == id else { return }
        stop.phase = .approved
        pendingFuelStop = stop
        fuelStopSheet = nil
        DriveAlerts.shared.removeFuelStop(id)
        approvedClearTask?.cancel()
        let delay = approvedBannerDuration
        approvedClearTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.publish()
            do { try await Task.sleep(for: .seconds(max(0.05, delay))) }
            catch { return }
            guard self.pendingFuelStop?.id == id, self.pendingFuelStop?.phase == .approved else { return }
            self.pendingFuelStop = nil
            await self.publish()
        }
    }

    func approveFuelStopForLater(_ id: UUID, vehicleID: UUID? = nil, centsPerLitre: Double? = nil) {
        guard !demo, let stop = pendingFuelStop, stop.id == id, stop.phase != .approved else { return }
        let resolvedVehicleID = vehicleID ?? stop.vehicleID
            ?? (real.activeVehicles.count == 1 ? real.activeVehicles.first?.id : todaySelectedVehicleID)
        let resolvedCents = centsPerLitre ?? stop.suggestedCentsPerLitre
            ?? resolvedVehicleID.flatMap { real.centsPerLitre(for: $0, at: stop.date) }
        if let carID = resolvedVehicleID, real.vehicle(carID) != nil,
           let cents = resolvedCents, cents.isFinite, cents > 0 {
            _ = real.save(FillUp(id: stop.id, vehicleID: carID, date: stop.date, centsPerLitre: cents))
        }
        let deferred = DeferredFillUp(id: stop.id, driveID: stop.driveID, vehicleID: resolvedVehicleID,
                                      date: stop.date, station: stop.station,
                                      stationLatitude: stop.stationLatitude,
                                      stationLongitude: stop.stationLongitude,
                                      suggestedCentsPerLitre: resolvedCents,
                                      fuelType: stop.fuelType, quotes: stop.quotes)
        var updated = deferredFillUps.filter { $0.id != stop.id }
        updated.append(deferred)
        deferredFillUps = updated
        markFuelStopApproved(id)
    }

    private func presentOrNotifyDeferredFillUpAfterDrive(driveID: UUID) {
        guard let deferred = deferredFillUps.first(where: { $0.driveID == driveID }) ?? deferredFillUps.first else { return }
        if UIApplication.shared.applicationState == .active && !demo {
            deferredFillUpPrompt = deferred
        } else {
            DriveAlerts.shared.notifyDeferredFillUp(deferred)
        }
    }

    func openPendingDeferredFillUpIfNeeded() {
        guard !demo, realTracker.active == nil, deferredFillUpPrompt == nil,
              UIApplication.shared.applicationState == .active,
              let next = deferredFillUps.first else { return }
        deferredFillUpPrompt = next
    }

    func dismissDeferredFillUp(_ id: UUID) {
        deferredFillUps.removeAll { $0.id == id }
        if deferredFillUpPrompt?.id == id { deferredFillUpPrompt = nil }
        DriveAlerts.shared.removeDeferredFillUp(id)
    }

    @discardableResult
    func saveDeferredFillUp(_ deferred: DeferredFillUp, vehicleID: UUID?, cents: Double, litres: Double, total: Double) -> Bool {
        guard !demo, cents.isFinite, cents > 0, litres.isFinite, litres > 0, total.isFinite, total > 0,
              let vehicleID, real.vehicle(vehicleID) != nil else { return false }
        let fill = FillUp(id: deferred.id, vehicleID: vehicleID, date: deferred.date,
                          litres: litres, centsPerLitre: cents, receiptTotal: total)
        guard real.save(fill) else { return false }
        dismissDeferredFillUp(deferred.id)
        openPendingDeferredFillUpIfNeeded()
        return true
    }

    func dismissFuelStop(_ id: UUID) {
        guard pendingFuelStop?.id == id else { return }
        approvedClearTask?.cancel()
        pendingFuelStop = nil
        fuelStopSheet = nil
        DriveAlerts.shared.removeFuelStop(id)
        scheduleSnapshot()
    }

    func disableFuelStops() {
        clearActiveDriveFuelStopTracking()
        approvedClearTask?.cancel()
        if let stop = pendingFuelStop { dismissFuelStop(stop.id) }
    }

    func saveFuelStop(_ stop: FuelStopSuggestion, vehicleID: UUID?, cents: Double, total: Double) -> Bool {
        let litres = total * 100 / cents
        return completeFuelStop(stop, vehicleID: vehicleID, cents: cents, litres: litres, total: total)
    }

    func completeFuelStop(_ stop: FuelStopSuggestion, vehicleID: UUID?, cents: Double, litres: Double, total: Double) -> Bool {
        guard !demo, pendingFuelStop?.id == stop.id, pendingFuelStop?.phase != .approved,
              cents.isFinite, cents > 0,
              total.isFinite, total > 0, litres.isFinite, litres > 0,
              let vehicleID, real.vehicle(vehicleID) != nil else { return false }
        let fill = FillUp(id: stop.id, vehicleID: vehicleID, date: stop.date, litres: litres,
                          centsPerLitre: cents, receiptTotal: total)
        guard real.save(fill) else { return false }
        dismissDeferredFillUp(stop.id)
        markFuelStopApproved(stop.id)
        return true
    }

    #if DEBUG
    private func configureCarPlayFillUpDemoSession() {
        isCarPlayFillUpDemoMode = true
        showDebugCarPlayHUD = true
        approvedBannerDuration = 2.2
        if demo { demo = false }
        onboarding.completeForDebug()
        DriveAlerts.shared.fuelStops = true
        if real.activeVehicles.isEmpty {
            var prado = Vehicle(name: "Prado", fuelType: "Diesel", make: "Toyota",
                                model: "LandCruiser Prado 250", year: "2025", average: 8.9,
                                appearance: .prado)
            prado.cityAverage = 10.2
            prado.highwayAverage = 7.8
            _ = real.save(prado, priceEntry: FillUp(vehicleID: prado.id, date: .distantPast, centsPerLitre: 193.9))
            selectTodayVehicle(prado.id)
        }
        isCarPlayConnected = true
    }

    func triggerDebugCarPlayFillUpStop() {
        Task { @MainActor in
            guard let active = realTracker.active else { return }
            debugStopCounter += 1
            let isSecond = debugStopCounter > 1
            let stationName = isSecond ? "Ampol Fitzroy" : "BP Clifton Hill"
            let cents = isSecond ? 194.5 : 195.9
            stationFinder = { _ in
                NearbyFuelStation(name: stationName, latitude: -37.7880, longitude: 144.9990)
            }
            stationPriceLookup = { _, _, _, _, _ in
                [
                    StationPumpPrices.Quote(id: "DSL", cents: cents, boardDate: "2026-12-15"),
                    StationPumpPrices.Quote(id: "PDSL", cents: cents + 14.0, boardDate: "2026-12-15")
                ]
            }
            isCarPlayConnected = true
            let fix = CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: -37.7880, longitude: 144.9990),
                altitude: 25, horizontalAccuracy: 5, verticalAccuracy: 5,
                course: 0, speed: 0, timestamp: Date()
            )
            observeAcceptedFixForFuelStop(active, fix: fix)
            await carPlayDisconnected()
            _ = try? await handleCarPlayConnected()
            await publish()
            _ = await DisplayBridge.shared.startActivityFromIntent()
        }
    }

    private func handleDebugCarPlayDemoURL(params: [URLQueryItem]) {
        let step = params.first { $0.name == "step" }?.value ?? "prepare"
        if let hud = params.first(where: { $0.name == "hud" })?.value {
            showDebugCarPlayHUD = hud == "1"
        }
        Task { @MainActor in
            switch step {
            case "prepare":
                if realTracker.active != nil { realTracker.end() }
                if demo { switchGarage(demo: false) }
                onboarding.completeForDebug()
                DriveAlerts.shared.fuelStops = true
                stationFinder = { _ in
                    NearbyFuelStation(name: "BP Clifton Hill", latitude: -37.7880, longitude: 144.9990)
                }
                stationPriceLookup = { _, _, _, _, _ in
                    [
                        StationPumpPrices.Quote(id: "DSL", cents: 195.9, boardDate: "2026-12-15"),
                        StationPumpPrices.Quote(id: "PDSL", cents: 209.9, boardDate: "2026-12-15")
                    ]
                }
                let prado: Vehicle
                if let existing = real.activeVehicles.first(where: { $0.appearance.isPrado }) ?? real.activeVehicles.first {
                    prado = existing
                } else {
                    let created = Vehicle(name: "Prado", fuelType: "Diesel", make: "Toyota",
                                          model: "LandCruiser Prado 250", year: "2025", average: 8.9,
                                          appearance: .prado)
                    _ = real.save(created, priceEntry: FillUp(vehicleID: created.id, date: .distantPast, centsPerLitre: 193.9))
                    prado = created
                }
                selectTodayVehicle(prado.id)
                _ = try? await handleCarPlayConnected()
                startFromToday()
                await publish()
                _ = await DisplayBridge.shared.startActivityFromIntent()

            case "stop_and_reconnect":
                guard let active = realTracker.active else { return }
                isCarPlayConnected = true
                let fix = CLLocation(
                    coordinate: CLLocationCoordinate2D(latitude: -37.7880, longitude: 144.9990),
                    altitude: 25, horizontalAccuracy: 5, verticalAccuracy: 5,
                    course: 0, speed: 0, timestamp: Date()
                )
                observeAcceptedFixForFuelStop(active, fix: fix)
                await carPlayDisconnected()
                _ = try? await handleCarPlayConnected()
                await publish()
                _ = await DisplayBridge.shared.startActivityFromIntent()

            default:
                break
            }
        }
    }
    #endif
}
