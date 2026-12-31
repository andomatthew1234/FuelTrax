import SwiftUI
import FuelCore

enum TourTarget: Hashable {
    case start, receiptDistance, receiptLitres, garageCar, garageAdd
}

@MainActor
final class TourLandmarks: ObservableObject {
    @Published private(set) var frames: [TourTarget: CGRect] = [:]
    let exampleTrip: Trip
    let exampleVehicleName: String?
    let exampleAppearance: VehicleAppearance?

    init() {
        let now = Date()
        let examples = GarageStore.exampleContents(now: now)
        let trip = examples.trips.last ?? Trip(vehicleID: nil, start: now, end: now)
        exampleTrip = trip
        let exampleVehicle = examples.vehicles.first { $0.id == trip.vehicleID }
        exampleVehicleName = exampleVehicle?.name
        exampleAppearance = exampleVehicle?.appearance
    }

    func register(_ frame: CGRect, for target: TourTarget) {
        guard frames[target] != frame else { return }
        frames[target] = frame
    }

    func remove(_ target: TourTarget, at previous: CGRect) {
        if frames[target] == previous { frames.removeValue(forKey: target) }
    }
}

private struct TourLandmarksKey: EnvironmentKey {
    static let defaultValue: TourLandmarks? = nil
}

extension EnvironmentValues {
    var tourLandmarks: TourLandmarks? {
        get { self[TourLandmarksKey.self] }
        set { self[TourLandmarksKey.self] = newValue }
    }
}

extension View {
    func tourTarget(_ target: TourTarget, when enabled: Bool = true) -> some View {
        modifier(TourTargetModifier(target: target, enabled: enabled))
    }

    func keepTourTargetVisible(_ target: TourTarget, inLongList: Bool = false) -> some View {
        modifier(TourScrollModifier(target: target, inLongList: inLongList))
    }
}

private struct TourScrollModifier: ViewModifier {
    let target: TourTarget
    let inLongList: Bool
    @Environment(\.tourLandmarks) private var tour
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass

    @ViewBuilder func body(content: Content) -> some View {
        if tour != nil && (typeSize.isAccessibilitySize || heightClass == .compact || inLongList) {
            ScrollViewReader { proxy in
                content.task {
                    await Task.yield()
                    if !Task.isCancelled { proxy.scrollTo(target, anchor: .center) }
                }
            }
        } else { content }
    }
}

private struct TourTargetModifier: ViewModifier {
    let target: TourTarget
    let enabled: Bool
    @Environment(\.tourLandmarks) private var tour
    @State private var previous = CGRect.null

    @ViewBuilder func body(content: Content) -> some View {
        if enabled, let tour {
            content.id(target)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global).integral } action: { frame in
                    previous = frame
                    tour.register(frame, for: target)
                }
                .onDisappear { tour.remove(target, at: previous) }
        } else { content }
    }
}

private enum TourStop: Int {
    case today, trips, garage

    var tab: Int {
        switch self {
        case .today: 0
        case .trips: 2
        case .garage: 3
        }
    }

    var title: String {
        switch self {
        case .today: "Today"
        case .trips: "Example trip"
        case .garage: "Garage"
        }
    }

    var text: String {
        switch self {
        case .today: "Tap Start when you leave. Tap Stop when you park."
        case .trips: "Open a receipt to adjust the distance or fuel used."
        case .garage: "Add a vehicle here. Open a car to change its fuel average or pump price."
        }
    }

    var targets: [TourTarget] {
        switch self {
        case .today: [.start]
        case .trips: [.receiptDistance, .receiptLitres]
        case .garage: [.garageCar, .garageAdd]
        }
    }
}

struct GuidedTour: View {
    let stop: Int
    let setStop: (Int) -> Void
    let onFinish: () -> Void

    @EnvironmentObject private var runtime: FuelRuntime
    @EnvironmentObject private var store: GarageStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var landmarks = TourLandmarks()
    @State private var calloutHeight: CGFloat = 112
    @AccessibilityFocusState private var readingCallout: Bool

    private var current: TourStop { TourStop(rawValue: stop) ?? .today }

    var body: some View {
        GeometryReader { available in
            let docked = typeSize.isAccessibilitySize || available.size.height < 430
            VStack(spacing: 0) {
                if docked {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            callout
                            preview(floating: false)
                                .frame(height: max(480, available.size.height * 0.9))
                        }
                    }
                    .id(stop)
                } else {
                    preview(floating: true)
                }
                controls
            }
        }
        .onChange(of: stop, initial: true) { _, _ in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                runtime.tripPath = []
                runtime.tab = current.tab
            }
        }
        .task(id: stop) {
            readingCallout = false
            await Task.yield()
            if !Task.isCancelled { readingCallout = true }
        }
    }

    private func preview(floating: Bool) -> some View {
        ZStack {
            HomeTabs(runtime: runtime, store: store, tracking: runtime.tracker)
                .environment(\.tourLandmarks, landmarks)
                .tint(.fuelAction)
                .disabled(true)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            GeometryReader { geo in
                let target = visibleTarget(in: geo.frame(in: .global))
                spotlight(target: target, size: geo.size)
                    .accessibilityHidden(true)
                if floating { floatingCallout(target: target, size: geo.size) }
            }
        }
        .clipped()
    }

    /// The actual controls report global frames through navigation and tab hosting boundaries.
    private func visibleTarget(in globalViewport: CGRect) -> CGRect? {
        let visible = current.targets.compactMap { target -> CGRect? in
            guard let frame = landmarks.frames[target] else { return nil }
            let clipped = frame.intersection(globalViewport)
            guard !clipped.isNull, clipped.width > 2, clipped.height > 2 else { return nil }
            return clipped.offsetBy(dx: -globalViewport.minX, dy: -globalViewport.minY)
        }
        guard let first = visible.first else { return nil }
        return visible.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -5, dy: -4)
    }

    private func spotlight(target: CGRect?, size: CGSize) -> some View {
        ZStack {
            Path { p in
                p.addRect(CGRect(origin: .zero, size: size))
                if let target { p.addRoundedRect(in: target, cornerSize: CGSize(width: 11, height: 11)) }
            }
            .fill(Color.black.opacity(0.44), style: FillStyle(eoFill: true))
            if let target {
                RoundedRectangle(cornerRadius: 11)
                    .stroke(Color.fuelYellow, lineWidth: 2)
                    .frame(width: target.width, height: target.height)
                    .position(x: target.midX, y: target.midY)
            }
        }
        .allowsHitTesting(false)
    }

    private func floatingCallout(target: CGRect?, size: CGSize) -> some View {
        let width = min(440, max(1, size.width - 32))
        let half = calloutHeight / 2
        let spaceBelow = target.map { size.height - $0.maxY } ?? 0
        let below = target.map { spaceBelow > calloutHeight + 24 || spaceBelow >= $0.minY } ?? false
        let preferred = target.map { below ? $0.maxY + 14 + half : $0.minY - 14 - half } ?? (size.height - half - 16)
        let center = min(max(half + 8, preferred), max(half + 8, size.height - half - 8))
        return ZStack {
            if let target {
                let edge = below ? center - half : center + half
                let tip = below ? target.maxY + 2 : target.minY - 2
                let x = min(max(target.midX, (size.width - width) / 2 + 18), (size.width + width) / 2 - 18)
                Path { p in
                    p.move(to: CGPoint(x: x, y: tip))
                    p.addLine(to: CGPoint(x: x - 9, y: edge))
                    p.addLine(to: CGPoint(x: x + 9, y: edge))
                    p.closeSubpath()
                }
                .fill(Color(.systemBackground))
                .accessibilityHidden(true)
            }
            callout
                .frame(width: width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { calloutHeight = $0 }
                .position(x: size.width / 2, y: center)
        }
    }

    private var callout: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(current.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tourHeading")
                .accessibilityFocused($readingCallout)
                .accessibilityLabel("Tour stop \(current.rawValue + 1) of 3. \(current.title)")
            Text(current.text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tourInstruction")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .foregroundStyle(.primary)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 14))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: current)
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                skip
                Spacer(minLength: 4)
                if current != .today { back }
                next
            }
            VStack(alignment: .trailing, spacing: 4) {
                HStack { skip; Spacer(); if current != .today { back } }
                next
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var skip: some View {
        Button("Skip Tour", action: finish)
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("tourSkip")
    }

    private var back: some View {
        Button("Back") { setStop(current.rawValue - 1) }
            .frame(minHeight: 44)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("tourBack")
    }

    private var next: some View {
        Button {
            if current == .garage { finish() } else { setStop(current.rawValue + 1) }
        } label: {
            Text("Next").fontWeight(.semibold)
                .frame(minWidth: 48)
        }
        .fuelPrimaryAction()
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("tourNext")
    }

    private func finish() {
        runtime.tripPath = []
        runtime.tab = 0
        onFinish()
    }
}
