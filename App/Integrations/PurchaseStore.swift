import Combine
import Foundation
import FuelIntegrations
import StoreKit
import UIKit

@MainActor
final class PurchaseStore: ObservableObject {
    static let shared: PurchaseStore = {
        #if DEBUG
        // Hosted XCTest must install its local StoreKit session before this process opens
        // a StoreKit client. Otherwise the first client can bind to the network sandbox.
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
        return PurchaseStore(startImmediately: !testing)
        #else
        return PurchaseStore()
        #endif
    }()
    @Published private(set) var purchased = Set<String>()
    @Published private(set) var products = [String: Product]()
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var demoPurchased: Set<String>
    @Published private(set) var activeTrial: OnboardingTrial?

    private let defaults: UserDefaults
    private let now: () -> Date
    private let trialKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.onboarding.proTrial")
    private var trialTimer: Task<Void, Never>?
    private var timeChanges: AnyCancellable?
    private var observer: Task<Void, Never>?
    private var revision = 0
    private let demoKey = FuelRuntime.testScopedPreferenceKey("FuelTrax.demo.simulatedProductIDs")
    private let release: Int

    init(release: Int = ProductRelease.current, startImmediately: Bool = true,
         defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.release = release
        self.defaults = defaults
        self.now = now
        demoPurchased = Set(defaults.stringArray(forKey: demoKey) ?? [])
        refreshTrialAccess()
        let notifications = NotificationCenter.default
        timeChanges = notifications.publisher(for: UIApplication.didBecomeActiveNotification)
            .merge(with: notifications.publisher(for: UIApplication.significantTimeChangeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshTrialAccess() }
        if startImmediately { startListening() }
    }

    func startListening() {
        guard observer == nil else { return }
        observer = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { break }
                await consume(result)
            }
        }
        Task { [weak self] in await self?.refresh() }
    }

    deinit {
        observer?.cancel()
        trialTimer?.cancel()
    }

    func grantOnboardingTrial() {
        OnboardingTrial.grantOnce(in: defaults, key: trialKey, at: now())
        refreshTrialAccess()
    }

    func refreshTrialAccess() {
        trialTimer?.cancel()
        let date = now()
        let grant = OnboardingTrial.read(from: defaults, key: trialKey)
        let active = grant.flatMap { $0.isActive(at: date) ? $0 : nil }
        if activeTrial != active { activeTrial = active }

        guard let grant, grant.expiration > date else { return }
        let boundary = date < grant.start ? grant.start : grant.expiration
        trialTimer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(boundary.timeIntervalSince(date))) }
            catch { return }
            self?.refreshTrialAccess()
        }
    }

    func owns(_ feature: ProFeature, isDemo: Bool = false) -> Bool {
        ProFeatureAccess.resolve(feature, purchasedIDs: isDemo ? demoPurchased : purchased,
                                 trial: isDemo ? nil : activeTrial, at: now()) != .free
    }

    func accessUpdates(for feature: ProFeature, isDemo: Bool) -> AnyPublisher<Bool, Never> {
        $purchased.combineLatest($demoPurchased, $activeTrial)
            .map { [now] owned, simulated, trial in
                ProFeatureAccess.resolve(feature, purchasedIDs: isDemo ? simulated : owned,
                                         trial: isDemo ? nil : trial, at: now()) != .free
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    func coverage(isDemo: Bool) -> ProCoverage? {
        ProCoverage.resolve(isDemo ? demoPurchased : purchased)
    }

    func offer(isDemo: Bool) -> CoverageProduct? {
        ProCoverage.offer(for: isDemo ? demoPurchased : purchased, release: release)
    }

    func refresh() async {
        await reloadEntitlements()
        if let offer = offer(isDemo: false) { await load(offer) }
    }

    private func reloadEntitlements() async {
        revision += 1
        let expected = revision
        var current = Set<String>()
        for await result in Transaction.currentEntitlements {
            guard case let .verified(transaction) = result,
                  transaction.productType == .nonConsumable, transaction.revocationDate == nil,
                  CoverageProduct.catalogue.contains(where: { $0.id == transaction.productID }) else { continue }
            current.insert(transaction.productID)
        }
        guard expected == revision else { return }
        purchased = current
        ready = true
    }

    private func load(_ offer: CoverageProduct) async {
        do {
            let results = try await Product.products(for: [offer.id])
            if let product = results.first(where: { $0.id == offer.id && $0.type == .nonConsumable }) {
                products[product.id] = product
            } else {
                message = "This product is currently unavailable in this storefront."
            }
        } catch {
            message = "The App Store could not load pricing. \(error.localizedDescription)"
        }
    }

    private func consume(_ result: VerificationResult<Transaction>) async {
        guard case let .verified(transaction) = result else {
            message = "The App Store could not verify this transaction."
            return
        }
        guard CoverageProduct.catalogue.contains(where: { $0.id == transaction.productID }) else { return }
        await reloadEntitlements()
        await transaction.finish()
        if let next = offer(isDemo: false) { await load(next) }
    }

    func buy(_ displayed: CoverageProduct, isDemo: Bool) async {
        guard !busy, displayed == offer(isDemo: isDemo) else { return }
        message = nil
        if isDemo {
            demoPurchased.insert(displayed.id)
            defaults.set(Array(demoPurchased), forKey: demoKey)
            message = "Demo coverage updated."
            return
        }
        guard ready else { return }
        busy = true
        defer { busy = false }
        // A restore or a purchase on another device may have changed the window since the sheet opened.
        await reloadEntitlements()
        guard displayed == offer(isDemo: false) else {
            message = "Your coverage changed. Review the updated offer."
            return
        }
        guard let product = products[displayed.id] else {
            await load(displayed)
            message = "Review the current price before purchasing."
            return
        }
        do {
            switch try await product.purchase() {
            case .success(let result): await consume(result)
            case .pending: message = "Awaiting App Store approval."
            case .userCancelled: break
            @unknown default: message = "Check your purchase status in the App Store."
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            message = purchased.isEmpty ? "No FuelTrax purchases were found." : "Your FuelTrax purchases have been restored."
        } catch { message = error.localizedDescription }
    }

    func resetDemo() {
        demoPurchased = []
        defaults.removeObject(forKey: demoKey)
        message = nil
    }
}
