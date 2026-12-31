import SwiftUI
import RealityKit
import FuelCore
import FuelIntegrations

/// The configurator owns the only interactive scene. Every other surface uses a bitmap.
struct VehicleStudioPreview: View {
    let vehicle: Vehicle
    var preferModel = false
    var preferArtwork = false
    var trailer: TowVisualStyle? = nil
    @State private var ready = false
    @State private var reset = 0
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    private var modelSpec: VehicleModelResource? {
        guard vehicle.appearance.preset?.artworkKey == nil else { return nil }
        guard !preferArtwork else { return nil }
        guard vehicle.appearance.photoID == nil || preferModel else { return nil }
        return vehicle.appearance.preset?.model3D
    }
    private var previewKey: StudioPreviewKey {
        StudioPreviewKey(appearance: vehicle.appearance)
    }

    var body: some View {
        GeometryReader { geometry in
            if let trailer {
                TowingConvoyArtwork(vehicle: vehicle, height: geometry.size.height, width: geometry.size.width, trailer: trailer)
            } else {
                ZStack(alignment: .bottomTrailing) {
                    if !ready || modelSpec == nil {
                        VehicleArtwork(vehicle: vehicle, size: max(1, geometry.size.height), style: .hero, baseOnly: true)
                            .offset(y: preferArtwork && vehicle.appearance.rideHeightID == "lifted" ? -7 : 0)
                    }
                    if preferArtwork && vehicle.appearance.isPrado && vehicle.appearance.photoID == nil {
                        PradoAppearanceArtworkLayer(appearance: vehicle.appearance)
                            .offset(y: vehicle.appearance.rideHeightID == "lifted" ? -7 : 0)
                        PradoAccessoryArtworkOverlay(appearance: vehicle.appearance,
                                                     reducedMotion: reducedMotion)
                            .offset(y: vehicle.appearance.rideHeightID == "lifted" ? -7 : 0)
                    }
                    if vehicle.appearance.preset?.model == "Q5", vehicle.appearance.photoID == nil {
                        Q5FinishOverlay(appearance: vehicle.appearance)
                    }
                    if vehicle.appearance.preset?.artworkKey != nil,
                       vehicle.appearance.photoID == nil {
                        VehicleAccessoryProfileOverlay(appearance: vehicle.appearance,
                                                       reducedMotion: reducedMotion)
                    }
                    if #available(iOS 18.0, *), let spec = modelSpec {
                        VehicleModelCanvas(url: VehicleArtworkImages.resource(spec.name, extension: "usdz"),
                                           spec: spec, appearance: vehicle.appearance,
                                           paintMaterials: spec.paintMaterialNames, paint: vehicle.appearance.paint?.swatchRGB,
                                           reset: reset, reducedMotion: reducedMotion) { success in
                            ready = success
                        }
                        .id(previewKey)
                        if ready {
                            HStack {
                                Text("Drag to rotate").font(.caption)
                                Spacer()
                                Button("Reset view", systemImage: "arrow.counterclockwise") { reset += 1 }
                                    .font(.caption).buttonStyle(.bordered)
                            }.padding(6)
                        }
                    }
                }
                .scaleEffect(preferArtwork && vehicle.appearance.isPrado ? 0.89 : 1)
            }
        }
        .onChange(of: modelSpec?.name) { ready = false }
        .onChange(of: previewKey) { ready = false }
        .onChange(of: trailer) { ready = false }
    }
}

private struct StudioPreviewKey: Hashable {
    let appearance: VehicleAppearance

    init(appearance: VehicleAppearance) {
        var rendered = appearance
        // Text and photo changes do not alter the model geometry. Avoid rebuilding
        // RealityKit while someone types a plate or edits their vehicle details.
        rendered.plateText = nil
        rendered.photoID = nil
        rendered.towVisualStyleID = nil
        rendered.towPaint = nil
        rendered.towRim = nil
        self.appearance = rendered
    }
}

@available(iOS 18.0, *)
private struct VehicleModelCanvas: UIViewRepresentable {
    let url: URL?
    let spec: VehicleModelResource
    let appearance: VehicleAppearance
    let paintMaterials: Set<String>
    let paint: UInt32?
    let reset: Int
    let reducedMotion: Bool
    let loaded: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(.clear)
        view.isOpaque = false
        let studio = context.coordinator
        studio.prepare(view)
        if let url {
            studio.load = Task { @MainActor [weak studio] in
                do {
                    let entity = try await Entity(contentsOf: url)
                    try Task.checkCancellation()
                    guard let studio else { return }
                    loaded(studio.install(entity, materials: paintMaterials))
                } catch { if !Task.isCancelled { loaded(false) } }
            }
        } else {
            let success = studio.install(StudioVehicleModel.make(name: spec.name, appearance: appearance), materials: paintMaterials)
            Task { @MainActor in loaded(success) }
        }
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        let studio = context.coordinator
        studio.reduced = reducedMotion
        studio.paint(paint, materials: paintMaterials)
        if reset != studio.lastReset { studio.lastReset = reset; studio.resetView() }
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        coordinator.load?.cancel()
        view.gestureRecognizers?.forEach(view.removeGestureRecognizer)
        view.scene.anchors.removeAll()
        coordinator.body = nil
        coordinator.root.children.removeAll()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let root = AnchorEntity(world: .zero)
        let turntable = Entity()
        let camera = PerspectiveCamera()
        var body: Entity?
        var load: Task<Void, Never>?
        var reduced = false
        var lastReset = 0
        var currentPaint: UInt32?
        private var painted: UInt32?
        private var yaw: Float = -0.55
        private var distance: Float = 3.4
        private var startZoom: Float = 3.4

        func prepare(_ view: ARView) {
            root.addChild(turntable); root.addChild(camera)
            view.scene.addAnchor(root)
            camera.camera.fieldOfViewInDegrees = 32
            for (position, intensity) in [(SIMD3<Float>(-2, 4, 3), Float(4200)), (SIMD3<Float>(2, 2, -3), Float(1800))] {
                let light = DirectionalLight()
                light.light.intensity = intensity
                light.look(at: .zero, from: position, relativeTo: nil)
                root.addChild(light)
            }
            resetView()
            let pan = UIPanGestureRecognizer(target: self, action: #selector(rotate(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            view.addGestureRecognizer(pan)
            view.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoom(_:))))
            view.isAccessibilityElement = true
            view.accessibilityLabel = "Interactive vehicle preview"
            view.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: "Rotate left") { [weak self] _ in self?.turn(by: -0.4); return true },
                UIAccessibilityCustomAction(name: "Rotate right") { [weak self] _ in self?.turn(by: 0.4); return true },
                UIAccessibilityCustomAction(name: "Zoom in") { [weak self] _ in self?.setDistance((self?.distance ?? 4) * 0.8); return true },
                UIAccessibilityCustomAction(name: "Zoom out") { [weak self] _ in self?.setDistance((self?.distance ?? 4) * 1.25); return true }
            ]
        }

        func install(_ entity: Entity, materials: Set<String>) -> Bool {
            let bounds = entity.visualBounds(relativeTo: nil)
            let longest = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
            guard longest.isFinite, longest > 0 else { return false }
            let factor = 2 / longest
            let normalised = Entity()
            normalised.addChild(entity)
            entity.position -= bounds.center
            normalised.scale = SIMD3(repeating: factor)
            entity.components.set(GroundingShadowComponent(castsShadow: true))
            turntable.addChild(normalised)
            body = entity
            painted = nil
            paint(currentPaint, materials: materials)
            return true
        }

        func paint(_ hex: UInt32?, materials: Set<String>) {
            currentPaint = hex
            guard let hex, painted != hex, let body else { return }
            let color = UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                                blue: CGFloat(hex & 255) / 255, alpha: 1)
            func apply(_ entity: Entity) {
                if var model = entity.components[ModelComponent.self] {
                    var changed = false
                    for i in model.materials.indices {
                        guard var material = model.materials[i] as? PhysicallyBasedMaterial,
                              let name = material.name, materials.contains(name) else { continue }
                        material.baseColor.tint = color
                        model.materials[i] = material; changed = true
                    }
                    if changed { entity.components.set(model) }
                }
                for child in entity.children { apply(child) }
            }
            apply(body); painted = hex
        }

        func resetView() {
            turntable.stopAllAnimations()
            yaw = -0.55; turn(by: 0); setDistance(3.4)
        }
        func turn(by delta: Float) {
            yaw += delta
            turntable.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
        }
        func setDistance(_ value: Float) {
            distance = min(6.0, max(2.3, value))
            camera.look(at: .zero, from: [0, distance * 0.20, distance], relativeTo: nil)
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
        @objc private func rotate(_ gesture: UIPanGestureRecognizer) {
            if gesture.state == .began {
                turntable.stopAllAnimations()
                let forward = turntable.orientation.act([0, 0, 1])
                yaw = atan2(forward.x, forward.z)
            }
            turn(by: Float(gesture.translation(in: gesture.view).x) * 0.011)
            gesture.setTranslation(.zero, in: gesture.view)
            guard gesture.state == .ended, !reduced else { return }
            yaw += min(0.75, max(-0.75, Float(gesture.velocity(in: gesture.view).x) * 0.00056))
            var target = turntable.transform
            target.rotation = simd_quatf(angle: yaw, axis: [0, 1, 0])
            turntable.move(to: target, relativeTo: root, duration: 0.26, timingFunction: .easeOut)
        }
        @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { startZoom = distance }
            setDistance(startZoom / max(0.1, Float(gesture.scale)))
        }
    }
}

/// Lightweight studio miniatures. Proportions differ by catalogue body style;
/// these are illustrative models, not manufacturer CAD or fitment references.
@available(iOS 18.0, *)
@MainActor enum StudioVehicleModel {
    private struct Shape {
        let length: Float
        let width: Float
        let height: Float
        let cabinLength: Float
        let cabinRear: Float
        let wheelbase: Float
        let bonnetLength: Float
        let ute: Bool
    }

    private static func shape(_ name: String) -> Shape {
        switch name {
        case "prado-250": Shape(length: 4.99, width: 1.98, height: 1.93, cabinLength: 2.75, cabinRear: -1.92, wheelbase: 2.85, bonnetLength: 1.15, ute: false)
        case "audi-q5-8r": Shape(length: 4.63, width: 1.90, height: 1.65, cabinLength: 2.65, cabinRear: -1.73, wheelbase: 2.81, bonnetLength: 1.25, ute: false)
        case "audi-q5": Shape(length: 4.66, width: 1.89, height: 1.66, cabinLength: 2.71, cabinRear: -1.76, wheelbase: 2.82, bonnetLength: 1.23, ute: false)
        case "subaru-impreza-hatch": Shape(length: 4.46, width: 1.78, height: 1.48, cabinLength: 2.55, cabinRear: -1.70, wheelbase: 2.67, bonnetLength: 1.12, ute: false)
        case "subaru-impreza-sedan": Shape(length: 4.63, width: 1.78, height: 1.46, cabinLength: 2.47, cabinRear: -1.60, wheelbase: 2.67, bonnetLength: 1.16, ute: false)
        case "toyota-hilux": Shape(length: 5.33, width: 1.86, height: 1.82, cabinLength: 2.10, cabinRear: -0.88, wheelbase: 3.09, bonnetLength: 1.27, ute: true)
        case "ford-ranger": Shape(length: 5.37, width: 1.92, height: 1.89, cabinLength: 2.18, cabinRear: -0.89, wheelbase: 3.27, bonnetLength: 1.31, ute: true)
        case "toyota-rav4": Shape(length: 4.60, width: 1.86, height: 1.69, cabinLength: 2.67, cabinRear: -1.78, wheelbase: 2.69, bonnetLength: 1.16, ute: false)
        case "mazda-cx5": Shape(length: 4.55, width: 1.84, height: 1.68, cabinLength: 2.61, cabinRear: -1.72, wheelbase: 2.70, bonnetLength: 1.22, ute: false)
        case "toyota-corolla": Shape(length: 4.38, width: 1.79, height: 1.44, cabinLength: 2.49, cabinRear: -1.65, wheelbase: 2.64, bonnetLength: 1.08, ute: false)
        default: Shape(length: 4.6, width: 1.8, height: 1.6, cabinLength: 2.5, cabinRear: -1.7, wheelbase: 2.7, bonnetLength: 1.2, ute: false)
        }
    }

    static func make(name: String, appearance: VehicleAppearance) -> Entity {
        let profile = shape(name)
        let root = Entity()
        let paint = color(appearance.paint?.swatchRGB ?? 0xC8C9C9)
        let accent = color(appearance.accentRGB ?? 0x303337)
        // A metallic material needs an image-based light; the studio has no skybox.
        // Keep paint legible in Simulator and on devices by using a lit matte finish.
        let body = SimpleMaterial(color: paint, isMetallic: false)
        let dark = SimpleMaterial(color: UIColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 1), isMetallic: false)
        let trimColor: UIColor = switch appearance.trimFinishID {
        case "black": UIColor(red: 0.10, green: 0.11, blue: 0.12, alpha: 1)
        case "silver": UIColor(red: 0.70, green: 0.72, blue: 0.73, alpha: 1)
        default: accent
        }
        let trim = SimpleMaterial(color: trimColor, isMetallic: true)
        let glassShade: CGFloat = switch appearance.glassTintID {
        case "dark": 0.13
        case "medium": 0.26
        default: 0.39
        }
        let glass = SimpleMaterial(color: UIColor(red: glassShade * 0.75, green: glassShade * 0.90,
                                                   blue: glassShade, alpha: 1), isMetallic: true)
        let lift: Float = appearance.rideHeightID == "lifted" && appearance.isPrado ? 0.13 : 0
        func box(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ material: SimpleMaterial,
                 raised: Bool = true, cornerRadius: Float = 0) {
            let entity = ModelEntity(mesh: .generateBox(size: size, cornerRadius: cornerRadius), materials: [material])
            entity.position = position + [0, raised ? lift : 0, 0]
            root.addChild(entity)
        }
        let bottom: Float = -0.37
        box([profile.width, 0.63, profile.length], [0, bottom + 0.48, 0], body, cornerRadius: 0.08)
        box([profile.width * 0.94, 0.10, profile.bonnetLength],
            [0, bottom + 0.83, profile.length / 2 - profile.bonnetLength / 2 - 0.10], body, cornerRadius: 0.035)
        let cabinCenter = profile.cabinRear + profile.cabinLength / 2
        box([profile.width * 0.79, profile.height - 0.98, profile.cabinLength],
            [0, bottom + 0.64 + (profile.height - 0.98) / 2, cabinCenter], body, cornerRadius: 0.09)
        box([profile.width * 0.802, 0.08, profile.cabinLength * 0.91],
            [0, bottom + profile.height - 0.28, cabinCenter], trim)
        for side: Float in [-1, 1] {
            box([0.018, profile.height * 0.27, profile.cabinLength * 0.77],
                [side * profile.width * 0.40, bottom + profile.height * 0.69, cabinCenter], glass)
            box([0.09, 0.09, 0.22],
                [side * profile.width * 0.48, bottom + 0.94, profile.length * 0.18], trim)
        }
        box([profile.width * 0.72, profile.height * 0.28, 0.025],
            [0, bottom + profile.height * 0.69, cabinCenter + profile.cabinLength * 0.49], glass)
        box([profile.width * 0.70, profile.height * 0.25, 0.025],
            [0, bottom + profile.height * 0.68, cabinCenter - profile.cabinLength * 0.49], glass)
        if appearance.isPrado, let grade = appearance.trimID, grade != "GX" {
            for side: Float in [-1, 1] {
                box([0.045, 0.06, profile.cabinLength * 0.77],
                    [side * profile.width * 0.34, bottom + profile.height - 0.20, cabinCenter], dark)
            }
            if grade == "Kakadu" || grade == "Altitude" {
                box([profile.width * 0.56, 0.025, grade == "Kakadu" ? 1.46 : 0.64],
                    [0, bottom + profile.height - 0.22, cabinCenter], glass)
            }
        }
        if profile.ute {
            box([profile.width * 0.87, 0.10, profile.length * 0.28],
                [0, bottom + 0.80, -profile.length * 0.34], dark)
            for side: Float in [-1, 1] {
                box([0.10, 0.24, profile.length * 0.28],
                    [side * profile.width * 0.45, bottom + 0.80, -profile.length * 0.34], body)
            }
        }
        let tire = SimpleMaterial(color: .black, isMetallic: false)
        let rimShade: UIColor = appearance.wheelStyleID == "dark" ? .darkGray : appearance.wheelStyleID == "bronze"
            ? UIColor(red: 0.55, green: 0.42, blue: 0.25, alpha: 1) : .lightGray
        let rim = SimpleMaterial(color: rimShade, isMetallic: false)
        let wheelRadius: Float
        switch appearance.isPrado ? appearance.wheelDiameterID : nil {
        case "17": wheelRadius = 0.32
        case "20": wheelRadius = 0.37
        default: wheelRadius = 0.34
        }
        let rimRadius = wheelRadius * (appearance.pradoPremiumWheels && appearance.wheelDiameterID == nil ? 0.72 : 0.64)
        for side: Float in [-1, 1] {
            for axle: Float in [-1, 1] {
                let position = SIMD3<Float>(side * (profile.width / 2 + 0.04), bottom + 0.43,
                                            axle * profile.wheelbase / 2)
                let wheel = ModelEntity(mesh: .generateCylinder(height: 0.19, radius: wheelRadius), materials: [tire])
                wheel.position = position
                wheel.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
                root.addChild(wheel)
                let disc = ModelEntity(mesh: .generateCylinder(height: 0.20, radius: rimRadius), materials: [rim])
                disc.position = position + [side * 0.015, 0, 0]
                disc.orientation = wheel.orientation
                root.addChild(disc)
                if appearance.isPrado {
                    let faceX = position.x + side * 0.12
                    let design = appearance.wheelDesignID ?? (appearance.pradoPremiumWheels ? "multi-spoke" : "five-spoke")
                    let spokes = design == "multi-spoke" ? 9 : 5
                    if design != "beadlock" {
                        for index in 0..<spokes {
                            let angle = 2 * Float.pi * Float(index) / Float(spokes)
                            let spoke = ModelEntity(mesh: .generateBox(size: [0.025, 0.055, rimRadius * 0.86]),
                                                    materials: [trim])
                            spoke.position = [faceX, position.y + cos(angle) * rimRadius * 0.48,
                                              position.z + sin(angle) * rimRadius * 0.48]
                            spoke.orientation = simd_quatf(angle: angle - .pi / 2, axis: [1, 0, 0])
                            root.addChild(spoke)
                        }
                    } else {
                        for index in 0..<12 {
                            let angle = 2 * Float.pi * Float(index) / 12
                            let bolt = ModelEntity(mesh: .generateBox(size: [0.025, 0.045, 0.045]), materials: [trim])
                            bolt.position = [faceX, position.y + cos(angle) * rimRadius * 0.89,
                                             position.z + sin(angle) * rimRadius * 0.89]
                            root.addChild(bolt)
                        }
                    }
                    if (appearance.tyreStyleID ?? (appearance.pradoAllTerrainTyres ? "all-terrain" : "road")) == "all-terrain" {
                        for index in 0..<12 {
                            let angle = 2 * Float.pi * Float(index) / 12
                            let tread = ModelEntity(mesh: .generateBox(size: [0.22, 0.075, 0.10]), materials: [tire])
                            tread.position = [position.x, position.y + cos(angle) * wheelRadius,
                                              position.z + sin(angle) * wheelRadius]
                            tread.orientation = simd_quatf(angle: angle, axis: [1, 0, 0])
                            root.addChild(tread)
                        }
                    }
                }
            }
        }
        let lamp = SimpleMaterial(color: appearance.lampStyleID == "smoked" ? .darkGray
            : UIColor(red: 0.88, green: 0.90, blue: 0.89, alpha: 1), isMetallic: false)
        let rearLamp = SimpleMaterial(color: UIColor(red: 0.75, green: 0.10, blue: 0.08, alpha: 1), isMetallic: false)
        for side: Float in [-1, 1] {
            box([0.38, 0.13, 0.025], [side * profile.width * 0.32, bottom + 0.80, profile.length / 2 + 0.009], lamp)
            box([0.28, 0.16, 0.025], [side * profile.width * 0.34, bottom + 0.80, -profile.length / 2 - 0.009], rearLamp)
        }
        box([profile.width * 0.35, 0.17, 0.03], [0, bottom + 0.60, profile.length / 2 + 0.02], trim)
        box([profile.width * 0.74, 0.075, 0.08], [0, bottom + 0.18, profile.length / 2], trim)
        if appearance.has(.roofRack) || appearance.has(.roofBasket) {
            for side: Float in [-1, 1] {
                box([0.055, 0.09, profile.cabinLength * 0.83],
                    [side * profile.width * 0.31, bottom + profile.height - 0.18, cabinCenter], dark)
            }
            for z in [-profile.cabinLength * 0.27, profile.cabinLength * 0.27] {
                box([profile.width * 0.67, 0.045, 0.07],
                    [0, bottom + profile.height - 0.10, cabinCenter + z], dark)
            }
        }
        if appearance.bonnetStripe == true {
            box([0.11, 0.012, profile.bonnetLength * 0.85],
                [0, bottom + 0.892, profile.length / 2 - profile.bonnetLength / 2], trim)
        }
        if appearance.preset != nil {
            let front = profile.length / 2 + 0.09
            let back = -profile.length / 2 - 0.09
            if appearance.has(.bullBar) {
                box([profile.width * 0.82, 0.09, 0.12], [0, bottom + 0.53, front], trim)
                for side: Float in [-1, 1] {
                    box([0.09, 0.52, 0.10], [side * profile.width * 0.34, bottom + 0.72, front], trim)
                }
            }
            if appearance.has(.snorkel) {
                box([0.11, 0.83, 0.11], [profile.width * 0.47, bottom + 1.23, 0.70], dark)
                box([0.23, 0.10, 0.16], [profile.width * 0.45, bottom + 1.68, 0.70], dark)
            }
            if appearance.has(.sideSteps) {
                for side: Float in [-1, 1] {
                    box([0.24, 0.06, profile.wheelbase * 0.67],
                        [side * profile.width * 0.51, bottom + 0.20, 0], trim)
                }
            }
            if appearance.has(.roofBasket) {
                let top = bottom + profile.height + 0.06
                for side: Float in [-1, 1] {
                    box([0.05, 0.15, profile.cabinLength * 0.68],
                        [side * profile.width * 0.30, top, cabinCenter], trim)
                }
                for end: Float in [-1, 1] {
                    box([profile.width * 0.64, 0.15, 0.05],
                        [0, top, cabinCenter + end * profile.cabinLength * 0.34], trim)
                }
            }
            if appearance.has(.lightBar) {
                box([profile.width * 0.64, 0.09, 0.09],
                    [0, bottom + profile.height + 0.10, cabinCenter + profile.cabinLength * 0.37], lamp)
            }
            if appearance.has(.awning) {
                box([0.16, 0.14, profile.cabinLength * 0.70],
                    [-profile.width * 0.46, bottom + profile.height - 0.10, cabinCenter], trim)
            }
            if appearance.has(.rearLadder) {
                for side: Float in [-1, 1] {
                    box([0.045, 0.88, 0.06], [side * 0.23, bottom + 1.10, back], trim)
                }
                for height in [0.75, 0.98, 1.21, 1.44] as [Float] {
                    box([0.50, 0.045, 0.06], [0, bottom + height, back], trim)
                }
            }
            if appearance.has(.spareWheel) {
                let spare = ModelEntity(mesh: .generateCylinder(height: 0.24, radius: 0.35), materials: [tire])
                spare.position = [0.35, bottom + 0.92 + lift, back - 0.10]
                spare.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                root.addChild(spare)
            }
            if appearance.has(.towHitch) {
                box([0.10, 0.09, 0.52], [0, bottom + 0.23, back - 0.15], trim)
                box([0.18, 0.18, 0.18], [0, bottom + 0.28, back - 0.44], trim)
            }

        }
        return root
    }

    private static func color(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
