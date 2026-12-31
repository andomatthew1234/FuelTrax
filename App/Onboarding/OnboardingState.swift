import Foundation
import Combine

@MainActor
final class OnboardingState: ObservableObject {
    enum Step: Int, Codable {
        case ignition = 1, cars, price, tour, pro, complete
    }

    private struct Progress: Codable {
        var step: Step
        var priceDrafts = [String: String]()
        var tourStop = 0
        var skippedPrice = false
    }

    @Published private var progress: Progress {
        didSet {
            if let data = try? JSONEncoder().encode(progress) { defaults.set(data, forKey: key) }
        }
    }
    private let defaults: UserDefaults
    private let key: String
    var step: Step { progress.step }
    var tourStop: Int { progress.tourStop }
    var skippedPrice: Bool { progress.skippedPrice }
    var priceDrafts: [String: String] {
        get { progress.priceDrafts }
        set { progress.priceDrafts = newValue }
    }

    init(garage: GarageStore, recoveringDrive: Bool, defaults: UserDefaults = .standard,
         key: String? = nil) {
        let key = key ?? FuelRuntime.testScopedPreferenceKey("fueltrax.firstLaunch.v1")
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           var saved = try? JSONDecoder().decode(Progress.self, from: data) {
            // Cars added during setup are real garage entries. Resume the saved step first.
            if saved.step == .pro { saved.step = .complete }
            progress = saved
        } else {
            let existing = garage.hadStoreAtOpen || recoveringDrive || !garage.vehicles.isEmpty || !garage.fills.isEmpty || !garage.trips.isEmpty
            progress = Progress(step: existing || garage.error != nil ? .complete : .ignition)
            if garage.error == nil, let data = try? JSONEncoder().encode(progress) {
                defaults.set(data, forKey: key)
            }
        }
    }

    func go(to step: Step) {
        guard progress.step != .complete, step != .complete else { return }
        progress.step = step
    }

    func beginTour(skippingPrice: Bool) {
        progress.skippedPrice = skippingPrice
        progress.tourStop = 0
        go(to: .tour)
    }

    func selectTourStop(_ stop: Int) {
        guard (0...2).contains(stop) else { return }
        progress.tourStop = stop
    }

    func finish(grantTrial: () -> Void = {}) {
        guard step == .tour || step == .pro else { return }
        grantTrial()
        progress = Progress(step: .complete)
    }

    #if DEBUG
    func completeForDebug() {
        progress = Progress(step: .complete)
    }
    #endif
}
