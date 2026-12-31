import SwiftUI
import UIKit
import FuelCore

private extension CGRect {
    var hasJourneyLayout: Bool {
        origin.x.isFinite && origin.y.isFinite &&
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0
    }
}

struct JourneyAnchor: Equatable {
    let bounds: CGRect
    let safeArea: UIEdgeInsets
    let inline: Bool
}

/// The system accessory has its own hosting view. Measure in the window so our
/// interactive surface and the accessory agree about the endpoint on every tab.
struct JourneyWindowProbe: UIViewRepresentable {
    let inline: Bool
    let report: (JourneyAnchor) -> Void

    final class Probe: UIView {
        var report: ((JourneyAnchor) -> Void)?
        var inline = false
        private var last: JourneyAnchor?

        func measure() {
            guard let window, bounds.width > 30, bounds.height > 0 else { return }
            let frame = convert(bounds, to: window)
            guard frame.hasJourneyLayout, frame.midY > window.bounds.midY,
                  frame.maxY <= window.bounds.maxY + 2 else { return }
            let new = JourneyAnchor(bounds: frame, safeArea: window.safeAreaInsets, inline: inline)
            guard new != last else { return }
            last = new
            DispatchQueue.main.async { [weak self] in self?.report?(new) }
        }

        override func layoutSubviews() { super.layoutSubviews(); measure() }
        override func didMoveToWindow() { super.didMoveToWindow(); measure() }
        override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); measure() }
    }

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.inline = inline
        view.report = report
        view.measure()
    }
}

enum JourneyField: Hashable, CaseIterable {
    case mark, vehicle, cost
}

private struct JourneyFieldPosition: Hashable {
    let field: JourneyField
    let expanded: Bool
}

private struct JourneyFieldFrames: PreferenceKey {
    static var defaultValue: [JourneyFieldPosition: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [JourneyFieldPosition: Anchor<CGRect>],
                       nextValue: () -> [JourneyFieldPosition: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    func journeyField(_ field: JourneyField, expanded: Bool, hidden: Bool) -> some View {
        anchorPreference(key: JourneyFieldFrames.self, value: .bounds) {
            [JourneyFieldPosition(field: field, expanded: expanded): $0]
        }
        .opacity(hidden ? 0 : 1)
    }
}

/// One map stays mounted for the life of the trip. One window-space geometry
/// drives the moving surface, shared amounts and direct manipulation in either direction.
struct JourneyPlayerPresentation: ViewModifier {
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var appearance
    @State private var anchor: JourneyAnchor?
    @State private var progress: CGFloat = 0
    @State private var presenting = false
    @State private var followsFinger = false
    @State private var travelHeight: CGFloat = 650
    @Namespace private var fields

    func body(content: Content) -> some View {
        let active = tracking.active
        let trip = runtime.activeTrip()
        let vehicle = runtime.store.vehicle(active?.vehicleID)
        let name = vehicle?.name ?? active?.context?.vehicleName ?? "Assign after drive"
        let expanded = active != nil && runtime.presentedDrive?.id == active?.id
        content
            .modifier(DriveAccessory(active: active != nil) {
                if let active, let trip {
                    ActiveDriveBanner(trip: trip, vehicleName: name, vehicle: vehicle, isLifting: presenting,
                                      open: { followsFinger = false; runtime.openDrivingMode(active.id) },
                                      drag: { drag($0, fromExpanded: false) },
                                      finishDrag: { end($0.translation, projectedHeight: $0.predictedEndTranslation.height, fromExpanded: false, id: active.id) },
                                      measure: { if anchor != $0 { anchor = $0 } })
                    .allowsHitTesting(!expanded)
                    .accessibilityHidden(expanded)
                }
            })
            .accessibilityHidden(expanded)
            .overlay {
                if let active, let trip {
                    GeometryReader { geometry in
                        let size = geometry.size
                        let windowFrame = geometry.frame(in: .global)
                        // A tab or accessory can briefly propose zero size while being removed.
                        if size.width.isFinite, size.height.isFinite, size.width > 24, size.height > 0,
                           windowFrame.hasJourneyLayout {
                            let fallback = CGRect(x: 12, y: max(0, size.height - 114), width: size.width - 24,
                                                  height: min(46, size.height))
                            let rect = anchor?.bounds.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY) ?? fallback
                            JourneySurface(runtime: runtime, tracking: tracking, driveID: active.id, trip: trip,
                                           vehicleName: name, vehicle: vehicle, appearance: appearance, namespace: fields,
                                           size: size, compact: rect, inline: anchor?.inline ?? false,
                                           safeArea: anchor?.safeArea ?? .zero, targetProgress: progress,
                                           fingerProgress: followsFinger ? progress : 0, followsFinger: followsFinger,
                                           reduced: reduceMotion, presenting: presenting,
                                           minimise: { followsFinger = false; runtime.presentedDrive = nil },
                                           drag: { drag($0, fromExpanded: true) },
                                           finishDrag: { end($0, projectedHeight: $1, fromExpanded: true, id: active.id) },
                                           cancelDrag: { settle(expanded: runtime.presentedDrive?.id == active.id) })
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { travelHeight = max($0 * 0.82, 140) }
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
                    .accessibilityAddTraits(.isModal)
                }
            }
            .statusBarHidden(expanded)
            .onChange(of: runtime.presentedDrive?.id, initial: true) { _, id in
                settle(expanded: id != nil && id == tracking.active?.id)
            }
            .onChange(of: active?.id) { _, current in
                if let presented = runtime.presentedDrive, presented.id != current {
                    runtime.presentedDrive = nil
                }
                if current == nil {
                    followsFinger = false
                    presenting = false
                    progress = 0
                }
            }
    }

    private func drag(_ delta: CGFloat, fromExpanded: Bool) {
        guard !reduceMotion else { return }
        followsFinger = true
        presenting = true
        let start: CGFloat = fromExpanded ? 1 : 0
        progress = min(1, max(0, start - delta / travelHeight))
    }

    private func end(_ translation: CGSize, projectedHeight: CGFloat, fromExpanded: Bool, id: UUID) {
        let direction: CGFloat = fromExpanded ? 1 : -1
        let distance = direction * translation.height
        let projected = direction * projectedHeight
        let commit = distance > abs(translation.width) && (distance > 80 || distance > 15 && projected > 65)
        if commit {
            if fromExpanded { runtime.presentedDrive = nil }
            else { runtime.openDrivingMode(id) }
        } else {
            settle(expanded: fromExpanded)
        }
    }

    private func settle(expanded: Bool) {
        if expanded { presenting = true }
        let target: CGFloat = expanded ? 1 : 0
        let animation: Animation
        if reduceMotion {
            animation = .easeOut(duration: 0.16)
        } else if followsFinger {
            animation = .spring(duration: 0.40, bounce: 0.06)
        } else {
            animation = .timingCurve(0.31, 0.12, 0.44, 1, duration: 0.39)
        }
        withAnimation(animation, completionCriteria: .removed) {
            progress = target
        } completion: {
            guard progress == target, (runtime.presentedDrive != nil) == expanded else { return }
            followsFinger = false
            if !expanded { presenting = false }
        }
    }
}

private struct JourneySurface: View, Animatable {
    let runtime: FuelRuntime
    let tracking: TrackingController
    let driveID: UUID
    let trip: Trip
    let vehicleName: String
    let vehicle: Vehicle?
    let appearance: ColorScheme
    let namespace: Namespace.ID
    let size: CGSize
    let compact: CGRect
    let inline: Bool
    let safeArea: UIEdgeInsets
    let targetProgress: CGFloat
    var fingerProgress: CGFloat
    let followsFinger: Bool
    let reduced: Bool
    let presenting: Bool
    let minimise: () -> Void
    let drag: (CGFloat) -> Void
    let finishDrag: (CGSize, CGFloat) -> Void
    let cancelDrag: () -> Void
    @State private var mapRegion = JourneyMapGestureRegion()

    var animatableData: CGFloat {
        // A swipe needs the intermediate layout for the shared fields. A tap can animate
        // the existing layers directly, leaving the live map and text layout at rest.
        get { fingerProgress }
        set { fingerProgress = newValue }
    }

    var body: some View {
        let p = min(1, max(0, followsFinger ? fingerProgress : targetProgress))
        let full = CGRect(origin: .zero, size: size)
        let plate = reduced ? full : blend(compact, full, p)
        let detailScale = reduced ? 1 : 0.82 + 0.18 * p
        let moving = followsFinger && !reduced && p > 0.001 && p < 0.999
        let radius = reduced ? 0 : (1 - p) * min(24, compact.height / 2)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius)
                .fill(Color.fuelInstrument)
                .frame(width: plate.width, height: plate.height)
                .position(x: plate.midX, y: plate.midY)
                .modifier(JourneyFade(progress: reduced ? 1 : p, start: 0, end: 0.36))
            DrivingMode(runtime: runtime, tracking: tracking, driveID: driveID, mapAppearance: appearance,
                        hidesMovingLabels: moving, minimise: minimise, mapRegion: mapRegion)
                .padding(.top, safeArea.top)
                .padding(.bottom, safeArea.bottom)
                .padding(.leading, safeArea.left).padding(.trailing, safeArea.right)
                .frame(width: full.width, height: full.height)
                .scaleEffect(detailScale, anchor: .topLeading)
                .offset(x: plate.minX, y: plate.minY)
                .modifier(JourneyFade(progress: reduced ? 1 : p, start: 0.14, end: 0.64))
            MiniJourneyLabel(trip: trip, vehicleName: vehicleName, vehicle: vehicle, inline: inline, hidesMovingLabels: moving)
                .frame(width: compact.width, height: compact.height)
                .position(x: followsFinger ? compact.midX : plate.minX + compact.width / 2,
                          y: followsFinger ? compact.midY : plate.minY + compact.height / 2)
                .modifier(JourneyFade(progress: reduced ? 1 : p, start: 0.33, end: 0))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .frame(width: full.width, height: full.height, alignment: .topLeading)
        .overlayPreferenceValue(JourneyFieldFrames.self) { anchors in
            if moving {
                GeometryReader { proxy in
                    ForEach(JourneyField.allCases, id: \.self) { field in
                        if let small = anchors[JourneyFieldPosition(field: field, expanded: false)],
                           let large = anchors[JourneyFieldPosition(field: field, expanded: true)] {
                            // The expanded layer already follows the travelling panel.
                            // Recover its resting frame before interpolating the shared fields.
                            let displayed = proxy[large]
                            let expandedBounds = CGRect(
                                x: (displayed.minX - plate.minX) / detailScale,
                                y: (displayed.minY - plate.minY) / detailScale,
                                width: displayed.width / detailScale,
                                height: displayed.height / detailScale
                            )
                            let rect = blend(proxy[small], expandedBounds, p)
                            if rect.hasJourneyLayout {
                                movingField(field, rect: rect, progress: p)
                            }
                        }
                    }
                }
                .accessibilityHidden(true).allowsHitTesting(false)
            }
        }
        .mask {
            RoundedRectangle(cornerRadius: radius)
                .frame(width: plate.width, height: plate.height)
                .position(x: plate.midX, y: plate.midY)
        }
        .opacity(presenting ? (reduced ? p : 1) : 0)
        .contentShape(Rectangle())
        .modifier(JourneyMinimisePanModifier(mapRegion: mapRegion, drag: drag, finish: finishDrag, cancel: cancelDrag))
    }

    /// Match each rendered field to an interpolated layout anchor. Both ends live
    /// in this host, so UIKit cannot substitute its centred fallback thumbnail.
    @ViewBuilder private func movingField(_ field: JourneyField, rect: CGRect, progress: CGFloat) -> some View {
        Color.clear
            .frame(width: rect.width, height: rect.height)
            .matchedGeometryEffect(id: field, in: namespace)
            .position(x: rect.midX, y: rect.midY)
        Group {
            switch field {
            case .mark:
                VehicleArtwork(vehicle: vehicle, size: min(rect.width, rect.height), style: .thumbnail)
            case .vehicle:
                Text(vehicleName).font(.system(size: max(13, rect.height * 0.77), weight: .semibold))
                    .foregroundStyle(appearance == .dark ? Color.white : Color(white: progress))
            case .cost:
                Text(trip.cost.map(FuelFormat.money) ?? "—")
                    .font(.system(size: max(14, rect.height * 0.80), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color(red: appearance == .dark ? 1 : progress,
                                           green: appearance == .dark ? 1 - 0.18 * progress : 0.82 * progress,
                                           blue: appearance == .dark ? 1 - 0.78 * progress : 0.22 * progress))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .matchedGeometryEffect(id: field, in: namespace, isSource: false)
    }

    private func blend(_ from: CGRect, _ to: CGRect, _ p: CGFloat) -> CGRect {
        CGRect(x: from.minX + (to.minX - from.minX) * p, y: from.minY + (to.minY - from.minY) * p,
               width: from.width + (to.width - from.width) * p, height: from.height + (to.height - from.height) * p)
    }
}

/// Only the opacity interpolates through these milestones on a button transition.
private struct JourneyFade: ViewModifier, Animatable {
    var progress: CGFloat
    let start: CGFloat
    let end: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(min(1, max(0, (progress - start) / (end - start))))
    }
}

/// Written by map layout and read only at touch-down. Updating it does not invalidate the player.
@MainActor
final class JourneyMapGestureRegion {
    var frame = CGRect.null
}

private struct JourneyMinimisePanModifier: ViewModifier {
    let mapRegion: JourneyMapGestureRegion
    let drag: (CGFloat) -> Void
    let finish: (CGSize, CGFloat) -> Void
    let cancel: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(JourneyMinimisePan(mapRegion: mapRegion, drag: drag, finish: finish, cancel: cancel))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .global)
                    .onChanged { value in
                        guard !mapRegion.frame.contains(value.startLocation),
                              value.translation.height > abs(value.translation.width) else { return }
                        drag(max(0, value.translation.height))
                    }
                    .onEnded { value in
                        guard !mapRegion.frame.contains(value.startLocation) else { return }
                        finish(value.translation, value.predictedEndTranslation.height)
                    }
            )
        }
    }
}

/// A pan on the stationary presentation tracks the finger while its contents move.
/// Map touches never enter this recognizer, even if the finger later leaves the map.
@available(iOS 18.0, *)
private struct JourneyMinimisePan: UIGestureRecognizerRepresentable {
    let mapRegion: JourneyMapGestureRegion
    let drag: (CGFloat) -> Void
    let finish: (CGSize, CGFloat) -> Void
    let cancel: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(mapRegion: mapRegion)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let movement = pan.translation(in: pan.view?.window)
        switch pan.state {
        case .began, .changed:
            drag(max(0, movement.y))
        case .ended:
            let velocity = pan.velocity(in: pan.view?.window)
            finish(CGSize(width: movement.x, height: movement.y), movement.y + velocity.y * 0.2)
        case .cancelled:
            cancel()
        default:
            break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let mapRegion: JourneyMapGestureRegion
        init(mapRegion: JourneyMapGestureRegion) { self.mapRegion = mapRegion }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let contact = touch.location(in: touch.window)
            let frame = mapRegion.frame
            guard frame.contains(contact) else { return true }
            return !UIBezierPath(roundedRect: frame, byRoundingCorners: [.topLeft, .topRight],
                                 cornerRadii: CGSize(width: 19, height: 19)).contains(contact)
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view?.window)
            return velocity.y > abs(velocity.x)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // Keep native scrolling available for tall layouts and accessibility text sizes.
            other is UIPanGestureRecognizer
        }
    }
}
