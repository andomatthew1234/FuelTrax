import SwiftUI

struct OnboardingFlow: View {
    @ObservedObject var state: OnboardingState
    @EnvironmentObject private var runtime: FuelRuntime
    @EnvironmentObject private var store: GarageStore
    @AccessibilityFocusState private var progressFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if state.step != .ignition { progressHeader }
            switch state.step {
            case .ignition:
                IgnitionView { state.go(to: .cars) }
            case .cars:
                OnboardingGarageStep(
                    onContinue: {
                        if store.activeVehicles.isEmpty { state.beginTour(skippingPrice: true) }
                        else { state.go(to: .price) }
                    },
                    onSkip: { state.beginTour(skippingPrice: true) }
                )
            case .price:
                OnboardingFuelPriceStep(onContinue: { state.beginTour(skippingPrice: false) })
            case .tour:
                GuidedTour(stop: state.tourStop, setStop: state.selectTourStop, onFinish: {
                    runtime.tab = 0
                    runtime.tripPath = []
                    runtime.showToday()
                    state.finish()
                })
            case .pro, .complete:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if state.step == .ignition { Color.fuelInk.ignoresSafeArea() }
            else { Color(.systemBackground).ignoresSafeArea() }
        }
        .preferredColorScheme(state.step == .ignition ? .dark : nil)
        .tint(.fuelAction)
        .onChange(of: state.step) { _, step in
            if step != .ignition && step != .complete { progressFocused = true }
        }
    }

    private var progressHeader: some View {
        HStack(spacing: 14) {
            if state.step != .tour || state.tourStop == 0 {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.headline)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Back").accessibilityIdentifier("onboardingBack")
            }
            Spacer()
            Text("Step \(state.step.rawValue) of 4")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Step \(state.step.rawValue) of 4")
                .accessibilityFocused($progressFocused)
        }
        .frame(minHeight: 44)
        .frame(maxWidth: 650)
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private func back() {
        switch state.step {
        case .cars: state.go(to: .ignition)
        case .price: state.go(to: .cars)
        case .tour: state.go(to: state.skippedPrice || store.activeVehicles.isEmpty ? .cars : .price)
        case .pro: state.go(to: .tour)
        default: break
        }
    }
}

private struct IgnitionView: View {
    let onStart: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 52

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 24)
                    HStack(spacing: 12) {
                        FuelMark(size: 52)
                        Text("FuelTrax")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                    }
                    .padding(.bottom, 28)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Track every trip")
                            .font(.system(size: headlineSize, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("ignitionTitle")
                        Text("Start a drive when you leave. See your fuel cost when you park.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 24)
                }
                .frame(maxWidth: 550, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 24)
                .frame(minHeight: bounds.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: onStart) {
                Text("Let’s get started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .fuelPrimaryAction()
            .accessibilityIdentifier("onboardingStart")
            .frame(maxWidth: 550)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
    }
}
