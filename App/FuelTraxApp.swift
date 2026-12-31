import SwiftUI
import FuelCore
import FuelIntegrations

@MainActor
final class FuelAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Core Location and Core Bluetooth can relaunch us before a window connects.
        _ = FuelRuntime.shared
        return true
    }
}

@main
struct FuelTraxApp: App {
    @UIApplicationDelegateAdaptor(FuelAppDelegate.self) private var appDelegate
    @StateObject private var runtime = FuelRuntime.shared
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            FuelLaunchPresentation {
                HomeShell(runtime: runtime, store: runtime.store, tracking: runtime.tracker, onboarding: runtime.onboarding)
                    .id(runtime.demo).environmentObject(runtime.store).environmentObject(runtime)
                    .environment(\.locale, Locale(identifier: "en_AU"))
                    .tint(.fuelAction)
                    .onOpenURL { runtime.open($0) }
                    .onChange(of: phase) { _, value in
                        if value == .active { runtime.refresh(); Task { await DriveAlerts.shared.refresh() } }
                    }
            }
        }
    }
}

struct HomeShell: View {
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var store: GarageStore
    @ObservedObject var tracking: TrackingController
    @ObservedObject var onboarding: OnboardingState
    var body: some View {
        Group {
            if runtime.demo || onboarding.step == .complete || tracking.active != nil {
                HomeTabs(runtime: runtime, store: store, tracking: tracking)
            } else {
                OnboardingFlow(state: onboarding)
                    .environmentObject(onboarding)
            }
        }
        .alert("Garage storage", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

struct HomeTabs: View {
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var store: GarageStore
    @ObservedObject var tracking: TrackingController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.tourLandmarks) private var tour
    @State private var tabArrival: TabArrival?

    var body: some View {
        TabView(selection: $runtime.tab) {
            NavigationStack { TodayView(tracking: tracking).modifier(TabArrivalMotion(tab: 0, arrival: tabArrival)).toolbar { demoControl } }
                .tabItem { Label("Today", systemImage: "fuelpump.fill") }
                .tag(0)
            NavigationStack {
                NearbyFuelStationsView(tracking: tracking, isRootTab: true)
                    .modifier(TabArrivalMotion(tab: 1, arrival: tabArrival))
            }
                .tabItem { Label("Fuel Map", systemImage: "map.fill") }
                .tag(1)
            NavigationStack(path: $runtime.tripPath) {
                HistoryHubView(runtime: runtime, tracking: tracking, arrival: tabArrival, demoControl: demoControl)
                    .navigationDestination(for: UUID.self) { TripDetail(id: $0) }
            }
                .tabItem { Label("History", systemImage: "chart.bar.xaxis") }
                .tag(2)
            NavigationStack { GarageView(tracking: tracking).modifier(TabArrivalMotion(tab: 3, arrival: tabArrival)).toolbar { demoControl } }
                .tabItem { Label("Garage", systemImage: "car.2.fill") }
                .tag(3)
        }
        .sheet(isPresented: Binding(get: { runtime.recommendationPicker != nil }, set: { if !$0 { runtime.recommendationPicker = nil } })) {
            NavigationStack {
                List(store.activeVehicles) { car in
                    Button(car.name) {
                        guard let session = runtime.recommendationPicker else { return }
                        Task {
                            await runtime.chooseRecommendationCar(car, session: session)
                            if runtime.recommendation(session) != nil { runtime.selectTodayVehicle(car.id) }
                            runtime.recommendationPicker = nil
                        }
                    }
                }
                .navigationTitle("Choose a vehicle")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { runtime.recommendationPicker = nil } } }
            }
        }
        .modifier(JourneyPlayerPresentation(runtime: runtime, tracking: tracking))
        .overlay {
            if !runtime.demo, let stop = runtime.activeFuelStop, tracking.active?.id == stop.driveID {
                ActiveFuelStopExperienceView(stop: stop, runtime: runtime, tracking: tracking)
                    .transition(.opacity)
            }
        }
        .sheet(item: $runtime.deferredFillUpPrompt) { deferred in
            DeferredFillUpPromptSheet(deferred: deferred, runtime: runtime)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        #if DEBUG
        .overlay(alignment: runtime.activeFuelStop?.phase == .enteringOnPhone ? .top : .bottom) {
            if runtime.showDebugCarPlayHUD {
                let phase = runtime.activeFuelStop?.phase
                let liftForDrivingStopButton = runtime.presentedDrive != nil && runtime.activeFuelStop == nil
                DebugCarPlayTileHUD()
                    .padding(.top, phase == .enteringOnPhone ? 54 : 0)
                    .padding(.bottom, phase == .enteringOnPhone ? 0 : (runtime.activeFuelStop != nil ? 168 : (liftForDrivingStopButton ? 92 : 96)))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if runtime.isCarPlayFillUpDemoMode, tracking.active != nil, runtime.activeFuelStop == nil {
                Button {
                    runtime.triggerDebugCarPlayFillUpStop()
                } label: {
                    Label("Simulate Servo Stop", systemImage: "fuelpump.circle.fill")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.fuelYellow)
                .padding(.top, 54)
                .padding(.trailing, 14)
                .accessibilityIdentifier("debugSimulateServoStop")
            }
        }
        #endif
        .onChange(of: runtime.tab) { previous, next in
            guard tour == nil, !reduceMotion, previous != next else { return }
            let direction: CGFloat = next > previous ? 1 : -1
            tabArrival = TabArrival(tab: next, offset: (layoutDirection == .rightToLeft ? -direction : direction) * 14)
        }

    }

    @ToolbarContentBuilder private var demoControl: some ToolbarContent {
        if runtime.demo {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Exit demo") { runtime.switchGarage(demo: false) }
                    .disabled(tracking.active != nil)
                    .accessibilityHint("Returns to your garage")
            }
        }
    }
}

private struct HistoryHubView<DemoToolbar: ToolbarContent>: View {
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    @ObservedObject private var social = SocialStore.shared
    let arrival: TabArrival?
    let demoControl: DemoToolbar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let primarySections: [FuelRuntime.HistorySection] = [.feed, .socials, .history]

    private var pickerBinding: Binding<FuelRuntime.HistorySection> {
        Binding(
            get: {
                runtime.historySection == .shareDrive ? .socials : runtime.historySection
            },
            set: { next in
                if reduceMotion {
                    runtime.historySection = next
                } else {
                    withAnimation(.snappy(duration: 0.30, extraBounce: 0.04)) {
                        runtime.historySection = next
                    }
                }
            }
        )
    }

    private var sectionBinding: Binding<FuelRuntime.HistorySection> {
        Binding(
            get: {
                if runtime.historySection == .shareDrive && social.activeShareDrive == nil {
                    return .socials
                }
                return runtime.historySection
            },
            set: { next in
                if reduceMotion {
                    runtime.historySection = next
                } else {
                    withAnimation(.snappy(duration: 0.30, extraBounce: 0.04)) {
                        runtime.historySection = next
                    }
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if let session = social.activeShareDrive {
                let viewingConvoy = runtime.historySection == .shareDrive
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                        runtime.historySection = viewingConvoy ? .socials : .shareDrive
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 7, height: 7)
                        Text("ShareDrive Live · \(session.participantIDs.count + 1) people")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(viewingConvoy ? "Back to Socials" : "Open Convoy ›")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.fuelYellow)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.fuelInk, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                    .padding(.horizontal, InstrumentLayout.pageInset)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            TabView(selection: sectionBinding) {
                HistoryFeedView(tracking: tracking)
                    .tag(FuelRuntime.HistorySection.feed)
                SocialsTabView(social: social, tracking: tracking)
                    .tag(FuelRuntime.HistorySection.socials)
                if social.activeShareDrive != nil {
                    ShareDriveTabView(social: social, tracking: tracking)
                        .tag(FuelRuntime.HistorySection.shareDrive)
                }
                MergedHistoryView(vehicleID: $runtime.filter,
                                  initialDate: runtime.dashboardReport?.day ?? .now,
                                  initialPeriod: runtime.dashboardReport?.period ?? .week)
                    .id(runtime.dashboardReport?.id)
                    .tag(FuelRuntime.HistorySection.history)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(Color(.systemGroupedBackground))
        .animation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04), value: runtime.historySection)
        .modifier(TabArrivalMotion(tab: 2, arrival: arrival))
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("History section", selection: pickerBinding) {
                    ForEach(primarySections) { section in
                        Text(section.rawValue).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 250)
            }
            demoControl
        }
    }
}

private struct TabArrival: Equatable {
    let tab: Int
    let offset: CGFloat
}

/// The native tab bar, toolbar and navigation stacks keep their system gestures.
/// Only the arriving tab's content moves, once per selection.
private struct TabArrivalMotion: ViewModifier {
    let tab: Int
    let arrival: TabArrival?

    func body(content: Content) -> some View {
        let distance = arrival?.tab == tab ? arrival?.offset ?? 0 : 0
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: arrival) { view, offset in
            view.offset(x: distance == 0 ? 0 : offset)
        } keyframes: { _ in
            MoveKeyframe(distance)
            CubicKeyframe(0, duration: 0.19)
        }
    }
}

#if DEBUG
private struct DebugCarPlayTileHUD: View {
    @ObservedObject private var bridge = DisplayBridge.shared

    var body: some View {
        if let drive = bridge.snapshot.active {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "car.circle.fill")
                    Text("CARPLAY WIDGET PREVIEW")
                        .tracking(0.8)
                }
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Color.fuelYellow)
                .padding(.horizontal, 8)

                DebugCarPlayTileCard(drive: drive, isDemo: bridge.snapshot.isDemo)
                    .frame(width: 288, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.55), radius: 14, y: 6)
            }
            .padding(6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
            .animation(.smooth(duration: 0.28), value: drive.fuelStop?.phase)
            .animation(.smooth(duration: 0.28), value: drive.fuelStopID)
        }
    }
}

private struct DebugCarPlayTileCard: View {
    let drive: FuelDisplayDrive
    let isDemo: Bool
    private let surface = Color(red: 0.105, green: 0.12, blue: 0.115)
    private let accent = Color(red: 1, green: 0.82, blue: 0.22)
    private let quietInk = Color(white: 0.82)
    private let approveGreen = Color(red: 0.24, green: 0.84, blue: 0.44)

    var body: some View {
        let image = drive.appearance.flatMap { SavedVehicleArtwork.thumbnail(for: $0) }
        Group {
            if let stop = drive.fuelStop {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: "fuelpump.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(accent)
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 34, height: 21)
                        }
                        Text(isDemo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(drive.costLabel)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                        if let start = drive.startedAt {
                            HStack(spacing: 2) {
                                Image(systemName: "clock")
                                Text(start, style: .timer)
                                    .monospacedDigit()
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(quietInk)
                        }
                    }
                    .frame(height: 26)

                    Rectangle().fill(.white.opacity(0.14)).frame(height: 1)

                    Group {
                        switch stop.phase {
                        case .suggested:
                            let priceText = stop.pricePerLitreLabel
                                .map { "Suggested fuel price: \($0) for \(stop.fuelType), check iPhone to approve." }
                                ?? "Suggested fuel price: unavailable for \(stop.fuelType), check iPhone to approve."
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("Log a fill-up?")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text("We've detected a possible fuel fill-up here.")
                                    .font(.system(size: 10, weight: .medium))
                                Text(priceText)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(quietInk)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.75)
                            }
                        case .enteringOnPhone:
                            HStack(spacing: 8) {
                                HStack(spacing: 4) {
                                    Image(systemName: "fuelpump.fill").foregroundStyle(accent)
                                    Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold)).foregroundStyle(quietInk)
                                    Image(systemName: "iphone")
                                }
                                .font(.system(size: 15, weight: .semibold))
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text("Continue on iPhone")
                                        .font(.system(size: 13, weight: .bold))
                                    Text(stop.pricePerLitreLabel.map { "\($0) · \(stop.fuelType)" } ?? "Entering fill-up on iPhone")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(quietInk)
                                }
                            }
                        case .approved:
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 17, weight: .bold))
                                Text("All good!")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(approveGreen)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: "fuelpump.fill")
                            .foregroundStyle(accent)
                        Text(isDemo ? "Demo · \(drive.vehicle)" : drive.vehicle)
                            .lineLimit(1)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    HStack(spacing: 6) {
                        Text(drive.costLabel)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 92, height: 52)
                        }
                    }
                    HStack {
                        Text("Trip cost")
                        Spacer()
                        if let start = drive.startedAt {
                            Image(systemName: "clock")
                            Text(start, style: .timer).monospacedDigit()
                        }
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(quietInk)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .foregroundStyle(.white)
        .background(surface)
    }
}
#endif
