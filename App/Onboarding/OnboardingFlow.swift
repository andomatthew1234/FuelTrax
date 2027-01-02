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

enum OnboardingCompassLayout {
    static let dialRadius: CGFloat = 108

    static func dialCenterOffset(in safeHeight: CGFloat) -> CGFloat {
        max(150, min(200, safeHeight * 0.28))
    }
}

private struct IgnitionView: View {
    let onStart: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 38

    var body: some View {
        GeometryReader { bounds in
            let dialCenterY = OnboardingCompassLayout.dialCenterOffset(in: bounds.size.height)
            let dialR = OnboardingCompassLayout.dialRadius

            ZStack(alignment: .top) {
                OnboardingCompassDial()
                    .frame(width: dialR * 2, height: dialR * 2)
                    .position(x: bounds.size.width / 2, y: dialCenterY)
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    Spacer()
                        .frame(height: dialCenterY + dialR + 28)

                    Spacer(minLength: 16)

                    VStack(spacing: 10) {
                        Text("Track every trip")
                            .font(.system(size: min(headlineSize, 46), weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("ignitionTitle")

                        Text("Start a drive when you leave. See your fuel cost when you park.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 320)
                    }
                    .padding(.horizontal, 24)

                    Spacer(minLength: 24)
                }
                .frame(maxWidth: 550)
                .frame(width: bounds.size.width, height: bounds.size.height)
            }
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

/// Restrained, Apple-native precision compass dial shared by FuelLaunchPresentation & IgnitionView.
struct OnboardingCompassDial: View {
    var rotationDegrees: Double = 0
    var ringOpacity: Double = 1
    var northOpacity: Double = 1
    var centerOpacity: Double = 1

    var body: some View {
        ZStack {
            // Subtle matte instrument plate
            Circle()
                .fill(Color(white: 0.085))
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
                .opacity(ringOpacity)

            // Inner hairline ring
            Circle()
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8)
                .padding(28)
                .opacity(ringOpacity)

            // Degree ticks (every 5 degrees, 72 total)
            ZStack {
                ForEach(0..<72, id: \.self) { step in
                    let deg = Double(step) * 5.0
                    let isCardinal = step % 18 == 0
                    let isMajor = step % 6 == 0
                    Capsule()
                        .fill(
                            step == 0
                                ? Color.fuelYellow
                                : (isCardinal ? Color.white.opacity(0.82) : (isMajor ? Color.white.opacity(0.34) : Color.white.opacity(0.14)))
                        )
                        .frame(width: isCardinal ? 2.2 : (isMajor ? 1.5 : 1.0),
                               height: isCardinal ? 11 : (isMajor ? 7 : 4))
                        .offset(y: -96)
                        .rotationEffect(.degrees(deg))
                }

                // Cardinal markers
                Group {
                    Text("N")
                        .foregroundStyle(Color.fuelYellow)
                        .offset(y: -74)
                    Text("E")
                        .foregroundStyle(Color.white.opacity(0.62))
                        .offset(x: 74)
                    Text("S")
                        .foregroundStyle(Color.white.opacity(0.62))
                        .offset(y: 74)
                    Text("W")
                        .foregroundStyle(Color.white.opacity(0.62))
                        .offset(x: -74)
                }
                .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .rotationEffect(.degrees(rotationDegrees))
            .opacity(ringOpacity)

            // Fixed top North pointer triangle
            CompassNorthTriangle()
                .fill(Color.fuelYellow)
                .frame(width: 10, height: 7)
                .offset(y: -112)
                .opacity(northOpacity)

            // Center FuelTrax wordmark
            VStack(spacing: 3) {
                HStack(spacing: 0) {
                    Text("Fuel")
                        .foregroundStyle(.white)
                    Text("Trax")
                        .foregroundStyle(Color.fuelYellow)
                }
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .tracking(-0.3)

                Text("0° N")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            .opacity(centerOpacity)
        }
    }
}

private struct CompassNorthTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
