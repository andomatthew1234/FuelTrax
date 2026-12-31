#if os(iOS)
import SwiftUI
import FuelCore

@MainActor
public enum SavedVehicleArtwork {
    private final class Key: NSObject {
        let appearance: VehicleAppearance
        let small: Bool
        init(_ appearance: VehicleAppearance, _ small: Bool) {
            self.appearance = appearance
            self.small = small
        }
        override var hash: Int { appearance.hashValue ^ small.hashValue }
        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? Key else { return false }
            return appearance == other.appearance && small == other.small
        }
    }
    private static let cache: NSCache<Key, UIImage> = {
        let cache = NSCache<Key, UIImage>()
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()

    public static func thumbnail(for appearance: VehicleAppearance) -> UIImage? {
        guard let base = VehicleArtworkImages.thumbnail(for: appearance) else { return nil }
        return image(base: base, appearance: appearance, thumbnail: true)
    }

    public static func image(base: UIImage, appearance: VehicleAppearance, thumbnail: Bool) -> UIImage {
        guard appearance.photoID == nil, appearance.preset != nil else { return base }
        let key = Key(appearance, thumbnail)
        if let hit = cache.object(forKey: key) { return hit }
        let prado = appearance.isPrado
        let width: CGFloat = prado ? 360 : 314
        let height: CGFloat = prado ? width * 660 / 1152 : 134
        let content = ZStack {
            Image(uiImage: base).resizable().scaledToFit()
            if prado {
                PradoAppearanceArtworkLayer(appearance: appearance)
                PradoAccessoryArtworkOverlay(appearance: appearance, reducedMotion: true)
            } else {
                if appearance.preset?.model == "Q5" { Q5FinishOverlay(appearance: appearance) }
                VehicleAccessoryProfileOverlay(appearance: appearance, reducedMotion: true)
            }
        }
        .frame(width: width, height: height)
        .scaleEffect(prado ? 0.89 : 1)
        .offset(y: prado && appearance.rideHeightID == "lifted" ? -7 : 0)
        let renderer = ImageRenderer(content: content)
        renderer.scale = (thumbnail ? 192 : 1100) / width
        guard let output = renderer.uiImage else { return base }
        cache.setObject(output, forKey: key, cost: (output.cgImage?.bytesPerRow ?? 0) * (output.cgImage?.height ?? 0))
        return output
    }
}

public struct Q5FinishOverlay: View {
    let appearance: VehicleAppearance

    public init(appearance: VehicleAppearance) { self.appearance = appearance }

    public var body: some View {
        let early = appearance.preset?.generation == "8R"
        Canvas { context, size in
            context.scaleBy(x: size.width / 314, y: size.height / 134)
            context.translateBy(x: 14, y: -2)
            context.scaleBy(x: 0.1615, y: 0.1615)
            let wheels = early ? [353, 1454] : [369, 1475]
            if let style = appearance.wheelStyleID, ["dark", "bronze"].contains(style) {
                let tone: Color = style == "dark" ? .black : Color(red: 0.53, green: 0.32, blue: 0.12)
                for x in wheels {
                    context.fill(Path(ellipseIn: CGRect(x: x-111, y: (early ? 670 : 659)-111, width: 222, height: 222)), with: .color(tone.opacity(0.54)))
                }
            }
            if appearance.glassTintID == "medium" || appearance.glassTintID == "dark" {
                let vertices: [(Int, Int)] = early
                    ? [(244,310),(404,183),(500,169),(913,164),(996,184),(1217,352),(793,338)]
                    : [(326,315),(433,210),(528,178),(946,175),(1030,189),(1250,350),(840,339)]
                var glass = Path()
                for (i,v) in vertices.enumerated() {
                    let p = CGPoint(x: v.0, y: v.1)
                    if i == 0 { glass.move(to: p) } else { glass.addLine(to: p) }
                }
                glass.closeSubpath()
                context.fill(glass, with: .color(.black.opacity(appearance.glassTintID == "dark" ? 0.57 : 0.30)))
            }
            if appearance.bonnetStripe == true {
                var stripe = Path()
                stripe.move(to: CGPoint(x: 1290,y: 350))
                stripe.addQuadCurve(to: CGPoint(x: 1620,y: 404), control: CGPoint(x: 1500,y: 368))
                context.stroke(stripe, with: .color(.black.opacity(0.82)), lineWidth: 7)
            }
        }
        .aspectRatio(314 / 134, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

public struct PradoAppearanceArtworkLayer: View {
    let appearance: VehicleAppearance

    public init(appearance: VehicleAppearance) { self.appearance = appearance }

    public var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * 1152 / 660)
            Canvas { context, size in
                context.scaleBy(x: size.width / 1152, y: size.height / 660)
                func polygon(_ points: [CGPoint]) -> Path {
                    var path = Path()
                    guard let first = points.first else { return path }
                    path.move(to: first)
                    for point in points.dropFirst() { path.addLine(to: point) }
                    path.closeSubpath()
                    return path
                }
                let tint = switch appearance.glassTintID {
                case "medium": 0.33
                case "dark": 0.69
                default: 0.0
                }
                if tint > 0 {
                    let windows: [[CGPoint]] = [
                        [CGPoint(x: 318, y: 186), CGPoint(x: 427, y: 65), CGPoint(x: 672, y: 65), CGPoint(x: 668, y: 186)],
                        [CGPoint(x: 711, y: 72), CGPoint(x: 845, y: 75), CGPoint(x: 846, y: 198), CGPoint(x: 709, y: 211)],
                        [CGPoint(x: 861, y: 75), CGPoint(x: 1038, y: 82), CGPoint(x: 1072, y: 196), CGPoint(x: 859, y: 199)]
                    ]
                    for window in windows { context.fill(polygon(window), with: .color(.black.opacity(tint))) }
                }
                if appearance.bonnetStripe == true {
                    context.fill(polygon([CGPoint(x: 445, y: 202), CGPoint(x: 483, y: 202),
                                          CGPoint(x: 308, y: 268), CGPoint(x: 277, y: 268)]),
                                 with: .color(.black.opacity(0.56)))
                }
                if appearance.lampStyleID == "smoked" {
                    context.fill(Path(roundedRect: CGRect(x: 56, y: 275, width: 52, height: 46), cornerRadius: 5), with: .color(.black.opacity(0.43)))
                    context.fill(Path(roundedRect: CGRect(x: 352, y: 270, width: 112, height: 52), cornerRadius: 5), with: .color(.black.opacity(0.43)))
                }
                if appearance.trimFinishID != nil || appearance.accentRGB != nil {
                    let trim: Color = switch appearance.trimFinishID {
                    case "black": Color(red: 0.08, green: 0.09, blue: 0.10)
                    case "silver": Color(red: 0.70, green: 0.72, blue: 0.72)
                    default: appearance.accentRGB.map {
                        Color(red: Double(($0 >> 16) & 0xFF) / 255,
                              green: Double(($0 >> 8) & 0xFF) / 255,
                              blue: Double($0 & 0xFF) / 255)
                    } ?? Color(red: 0.21, green: 0.22, blue: 0.23)
                    }
                    var grille = Path()
                    grille.move(to: CGPoint(x: 112, y: 267))
                    grille.addLine(to: CGPoint(x: 344, y: 268))
                    context.stroke(grille, with: .color(trim.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                }
                let wheels: [(CGPoint, CGFloat, CGFloat)] = [
                    (CGPoint(x: 617, y: 486), 50, 76),
                    (CGPoint(x: 1034, y: 456), 42, 74)
                ]
                for (center, radiusX, radiusY) in wheels {
                    let rim = CGRect(x: center.x - radiusX, y: center.y - radiusY,
                                     width: radiusX * 2, height: radiusY * 2)
                    switch appearance.wheelStyleID {
                    case "dark": context.fill(Path(ellipseIn: rim), with: .color(.black.opacity(0.46)))
                    case "bronze": context.fill(Path(ellipseIn: rim), with: .color(Color(red: 0.52, green: 0.32, blue: 0.13).opacity(0.38)))
                    default: break
                    }
                    let spoke: Color = switch appearance.wheelStyleID {
                    case "dark": Color(white: 0.38)
                    case "bronze": Color(red: 0.79, green: 0.54, blue: 0.28)
                    default: Color(white: 0.78)
                    }
                    if ["multi-spoke", "beadlock"].contains(appearance.wheelDesignID ?? "") {
                        let beadlock = appearance.wheelDesignID == "beadlock"
                        context.fill(Path(ellipseIn: rim), with: .color(Color(white: 0.09)))
                        context.stroke(Path(ellipseIn: rim), with: .color(spoke), lineWidth: beadlock ? 8 : 4)
                        let count = beadlock ? 6 : 14
                        for index in 0..<count {
                            let angle = Double(index) * 2 * .pi / Double(count)
                            let tip = CGPoint(x: center.x + cos(angle) * radiusX * 0.94,
                                              y: center.y + sin(angle) * radiusY * 0.94)
                            var spokePath = Path()
                            spokePath.move(to: center)
                            spokePath.addLine(to: tip)
                            context.stroke(spokePath, with: .color(spoke), lineWidth: beadlock ? 13 : 4)
                        }
                        context.fill(Path(ellipseIn: rim.insetBy(dx: radiusX * 0.73, dy: radiusY * 0.73)), with: .color(Color(white: 0.23)))
                    }
                    if appearance.wheelDiameterID == "17" || appearance.wheelDiameterID == "20" {
                        let inset: CGFloat = appearance.wheelDiameterID == "17" ? 11 : 2
                        context.stroke(Path(ellipseIn: rim.insetBy(dx: inset, dy: inset)), with: .color(spoke.opacity(0.8)), lineWidth: 3)
                    }
                    if appearance.tyreStyleID == "all-terrain" {
                        let tyre = rim.insetBy(dx: -27, dy: -37)
                        context.stroke(Path(ellipseIn: tyre), with: .color(.black.opacity(0.30)), style: StrokeStyle(lineWidth: 9, dash: [13, 12]))
                    }
                }
            }
            .frame(width: width, height: width * 660 / 1152)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Accessory silhouettes share the Prado artwork's coordinate system. They are
/// presentation aids, rather than a claim that a part fits a particular trim.
public struct PradoAccessoryArtworkOverlay: View {
    let appearance: VehicleAppearance
    let reducedMotion: Bool

    public init(appearance: VehicleAppearance, reducedMotion: Bool) {
        self.appearance = appearance
        self.reducedMotion = reducedMotion
    }

    public var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * 1152 / 660)
            ZStack {
                ForEach(VehicleAccessory.pradoEquipment.filter(appearance.has)) { accessory in
                    PradoAccessoryArtworkLayer(accessory: accessory, hasRack: appearance.has(.roofRack), hasSpare: appearance.has(.spareWheel))
                        .padding(.horizontal, -width * 0.06)
                        .padding(.vertical, -width * 0.04)
                        .transition(reducedMotion ? .opacity :
                            .asymmetric(insertion: .offset(y: accessory == .sideSteps || accessory == .towHitch ? 12 : -12)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.97)), removal: .opacity))
                }
            }
            .frame(width: width, height: width * 660 / 1152)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reducedMotion ? .easeOut(duration: 0.12) :
                .spring(response: 0.36, dampingFraction: 0.78), value: appearance.pradoAccessories)
            .animation(reducedMotion ? .easeOut(duration: 0.12) :
                .spring(response: 0.36, dampingFraction: 0.78), value: appearance.roofRack)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PradoAccessoryArtworkLayer: View {
    let accessory: VehicleAccessory
    let hasRack: Bool
    let hasSpare: Bool

    // Mounts use the source photograph's 1152 x 660 coordinate system.
    private var mount: CGRect {
        switch accessory {
        case .bullBar: CGRect(x: 22, y: 253, width: 477, height: 230)
        case .roofRack: CGRect(x: 426, y: -2, width: 556, height: 55)
        case .snorkel: CGRect(x: 638, y: 45, width: 95, height: 207)
        case .sideSteps: CGRect(x: 690, y: 449, width: 287, height: 73)
        case .roofBasket: CGRect(x: 423, y: hasRack ? -32 : -21, width: 570, height: 66)
        case .lightBar: CGRect(x: 421, y: 12, width: 252, height: 43)
        case .awning: CGRect(x: 707, y: 23, width: 361, height: 49)
        case .rearLadder: CGRect(x: hasSpare ? 1060 : 1090, y: 181, width: 65, height: 251)
        case .spareWheel: CGRect(x: 1090, y: 243, width: 114, height: 181)
        case .towHitch: CGRect(x: 1101, y: 436, width: 88, height: 49)
        default: .zero
        }
    }

    private static let images: [VehicleAccessory: UIImage] = Dictionary(
        uniqueKeysWithValues: VehicleAccessory.pradoEquipment.compactMap { part in
            guard let url = VehicleArtworkImages.resource("prado-gear-" + part.rawValue, extension: "webp"),
                  let image = UIImage(contentsOfFile: url.path) else { return nil }
            return (part, image)
        })

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / (1152 * 1.12)
            if let image = Self.images[accessory] {
                Image(uiImage: image)
                    .resizable().interpolation(.high)
                    .frame(width: mount.width * scale, height: mount.height * scale)
                    .shadow(color: .black.opacity(0.25), radius: 1.4 * scale, y: 1.8 * scale)
                    .position(x: (mount.midX + 1152 * 0.06) * scale,
                              y: mount.midY * scale + (geometry.size.height - 660 * scale) / 2)
            }
        }
    }
}

/// Catalogue art uses a shared 314 × 134 side-profile canvas. The landmarks
/// below keep gear aligned to each roof and sill without touching the PDF art.
public struct VehicleAccessoryProfileOverlay: View {
    let appearance: VehicleAppearance
    let reducedMotion: Bool

    public init(appearance: VehicleAppearance, reducedMotion: Bool) {
        self.appearance = appearance
        self.reducedMotion = reducedMotion
    }

    public var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * 314 / 134)
            ZStack {
                if appearance.preset?.model != "Q5" {
                    CatalogueFinishLayer(appearance: appearance, mounts: ProfileAccessoryLandmarks(appearance.preset?.artworkKey))
                }
                if let rgb = appearance.accentRGB {
                    let mounts = ProfileAccessoryLandmarks(appearance.preset?.artworkKey)
                    let scale = width / 314
                    let colour = Color(red: Double((rgb >> 16) & 255) / 255,
                                       green: Double((rgb >> 8) & 255) / 255,
                                       blue: Double(rgb & 255) / 255)
                    Capsule().fill(colour)
                        .frame(width: (mounts.step.upperBound - mounts.step.lowerBound) * scale,
                               height: 3 * scale)
                        .position(x: (mounts.step.upperBound + mounts.step.lowerBound) * 0.5 * scale,
                                  y: (mounts.sillY - 3) * scale)
                }
                ForEach(appearance.availableAccessories.filter(appearance.has)) { accessory in
                    VehicleAccessoryProfileLayer(accessory: accessory,
                        profile: ProfileAccessoryLandmarks(appearance.preset?.artworkKey), hasRack: appearance.has(.roofRack), hasBasket: appearance.has(.roofBasket))
                        .transition(reducedMotion ? .opacity :
                            .asymmetric(insertion: .offset(y: accessory == .sideSteps || accessory == .towHitch ? 8 : -8)
                                .combined(with: .opacity), removal: .opacity))
                }
            }
            .frame(width: width, height: width * 134 / 314)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reducedMotion ? .easeOut(duration: 0.12) :
                .spring(response: 0.36, dampingFraction: 0.78), value: appearance.accessories)
            .animation(reducedMotion ? .easeOut(duration: 0.12) :
                .spring(response: 0.36, dampingFraction: 0.78), value: appearance.roofRack)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Attachment points measured on the 314 × 134 studio artwork.
private struct ProfileAccessoryLandmarks {
    let artworkKey: String
    let roof: ClosedRange<CGFloat>
    let roofFeet: (rear: CGFloat, front: CGFloat)
    let step: ClosedRange<CGFloat>
    let nose: CGFloat
    let roofY: CGFloat
    let sillY: CGFloat
    let rearX: CGFloat
    let windscreenFoot: CGFloat

    init(_ key: String?) {
        artworkKey = key ?? ""
        let mounts: (ClosedRange<CGFloat>, CGFloat, CGFloat, CGFloat, CGFloat, (CGFloat,CGFloat), ClosedRange<CGFloat>, CGFloat)
        switch key {
        case "audi-q5-8r": mounts = (83...161, 21, 111, 26, 207, (21,21), 101...220, 296)
        case "audi-q5": mounts = (91...164, 22, 111, 23, 213, (22,22), 103...223, 296)
        case "subaru-impreza-hatch": mounts = (82...156, 38, 121, 35, 220, (39,38), 96...217, 297)
        case "subaru-impreza-sedan": mounts = (99...163, 32, 115, 34, 224, (32,32), 96...217, 296)
        case "toyota-corolla": mounts = (91...157, 26, 114, 23, 223, (26,26), 96...217, 296)
        case "toyota-hilux": mounts = (110...180, 19, 101, 17, 221, (19,24), 103...223, 296)
        case "jimny-3d": mounts = (81...155, 31, 110, 58, 191, (31, 31), 122...195, 261)
        case "commodore-vf-sedan": mounts = (104...159, 41, 119, 21, 211, (42, 42), 101...218, 296)
        case "commodore-vf-wagon": mounts = (64...157, 45, 120, 21, 213, (46, 45), 104...221, 296)
        case "landcruiser-79": mounts = (121...183, 26, 105, 32, 216, (26, 28), 118...218, 287)
        case "subaru-outback": mounts = (80...157, 23, 110, 21, 221, (23, 24), 110...213, 294)
        case "golf-gti-75": mounts = (86...154, 26, 113, 26, 217, (26, 27), 100...217, 293)
        case "ford-everest": mounts = (81...163, 24, 110, 27, 218, (24, 26), 115...215, 285)
        case "landcruiser-300": mounts = (77...161, 24, 108, 30, 215, (24, 25), 115...214, 285)
        case "model-y-juniper": mounts = (100...162, 29, 115, 18, 214, (30, 31), 101...216, 294)
        case "isuzu-dmax": mounts = (119...176, 26, 106, 23, 216, (26, 29), 105...220, 294)
        case "mitsubishi-triton": mounts = (109...173, 27, 109, 20, 214, (27, 28), 110...217, 294)
        case "kia-carnival": mounts = (77...173, 25, 114, 22, 231, (25, 27), 105...218, 295)
        case "hyundai-i30": mounts = (87...157, 26, 113, 22, 220, (27, 27), 92...217, 295)
        case "mini-cooper": mounts = (99...167, 38, 117, 45, 204, (38, 39), 102...206, 269)
        case "byd-shark": mounts = (109...173, 39, 118, 18, 218, (39,40), 105...220, 295)
        case "ranger-px": mounts = (110...176, 32, 108, 27, 220, (32,34), 103...217, 288)
        case "model3-highland": mounts = (102...159, 41, 118, 17, 222, (41,40), 98...222, 294)
        case "cybertruck": mounts = (124...174, 48, 116, 18, 262, (48,38), 102...228, 295)
        case "ford-ranger": mounts = (114...180, 30, 107, 24, 222, (30,31), 104...227, 294)
        case "toyota-rav4": mounts = (89...165, 20, 107, 23, 217, (20,23), 104...219, 292)
        case "mazda-cx5": mounts = (86...157, 22, 109, 25, 211, (22,22), 101...216, 289)
        default: mounts = (70...150, 23, 103, 16, 205, (23,23), 96...217, 296)
        }
        (roof, roofY, sillY, rearX, windscreenFoot, roofFeet, step, nose) = mounts
    }
}

private struct CatalogueFinishLayer: View {
    let appearance: VehicleAppearance
    let mounts: ProfileAccessoryLandmarks

    private static let sportRims: [String: UIImage] = Dictionary(uniqueKeysWithValues:
        ["rim-vf-split-spoke", "rim-gti-blade"].compactMap { name in
            guard let url = VehicleArtworkImages.resource(name, extension: "webp"),
                  let image = UIImage(contentsOfFile: url.path) else { return nil }
            return (name, image)
        })

    private var detail: (glass: [(CGFloat, CGFloat)], wheels: [CGFloat], axleY: CGFloat, rimRadius: CGFloat) {
        switch appearance.preset?.artworkKey {
        case "jimny-3d": ([(77, 39), (174, 39), (186, 63), (76, 63)], [91, 229], 110, 14)
        case "commodore-vf-sedan": ([(80, 58), (96, 49), (127, 46), (151, 47), (176, 52), (206, 71), (85, 66)], [78, 251], 110, 17)
        case "commodore-vf-wagon": ([(45, 67), (58, 52), (110, 48), (153, 50), (177, 55), (207, 74), (45, 69)], [79, 253], 111, 17)
        case "landcruiser-79": ([(119, 33), (185, 34), (210, 58), (118, 58)], [86, 251], 109, 14)
        case "subaru-outback": ([(57, 48), (77, 36), (144, 33), (170, 35), (211, 59), (106, 54)], [78, 245], 107, 17)
        case "golf-gti-75": ([(69, 54), (80, 33), (147, 32), (174, 37), (210, 61), (72, 55)], [67, 245], 106, 18)
        case "ford-everest": ([(61, 49), (77, 35), (145, 34), (172, 35), (202, 54), (65, 53)], [84, 247], 109, 15)
        case "landcruiser-300": ([(59, 47), (61, 34), (171, 34), (192, 41), (210, 55), (63, 53)], [86, 243], 108, 16)
        case "model-y-juniper": ([(59, 42), (87, 35), (130, 30), (158, 32), (185, 40), (209, 59), (79, 53)], [70, 251], 106, 18)
        case "isuzu-dmax": ([(111, 50), (114, 32), (173, 31), (190, 37), (207, 54)], [78, 251], 108, 15)
        case "mitsubishi-triton": ([(110, 47), (111, 32), (170, 31), (190, 38), (205, 54)], [77, 250], 107, 15)
        case "kia-carnival": ([(37, 56), (55, 35), (177, 32), (198, 37), (228, 60), (37, 56)], [74, 252], 108, 15)
        case "hyundai-i30": ([(62, 52), (83, 34), (132, 31), (165, 34), (211, 59), (65, 54)], [64, 247], 106, 17)
        case "mini-cooper": ([(68, 63), (87, 46), (170, 45), (191, 64), (72, 64)], [78, 233], 110, 15)
        case "byd-shark": ([(113,45),(178,46),(186,49),(210,65),(112,65)], [75,250], 111, 15)
        case "ranger-px": ([(115,38),(169,37),(183,41),(207,59),(117,57)], [80,245], 110, 15)
        case "model3-highland": ([(59,56),(98,44),(130,42),(157,43),(186,49),(216,69),(74,64)], [69,252], 109, 17)
        case "cybertruck": ([(119,48),(172,39),(259,68),(116,64)], [70,260], 109, 17)
        case "ford-ranger": ([(113,36),(123,34),(175,34),(187,38),(216,58),(118,58),(113,55)], [78,253], 109, 15)
        case "toyota-hilux": ([(110,28),(119,25),(173,26),(186,29),(216,47),(215,54),(117,50),(110,40)], [77,249], 107, 15)
        case "toyota-rav4": ([(62,42),(86,27),(96,24),(162,25),(174,29),(212,53),(198,57),(71,51),(63,48)], [78,245], 107, 15)
        case "mazda-cx5": ([(67,36),(86,29),(109,25),(148,25),(164,29),(182,38),(205,55),(165,54),(81,50)], [74,243], 105, 16)
        case "toyota-corolla": ([(69,51),(82,40),(93,33),(122,30),(154,31),(172,35),(217,57),(216,61),(131,59),(91,55)], [64,247], 107, 16)
        case "subaru-impreza-hatch": ([(56,54),(80,45),(110,41),(143,41),(165,44),(186,54),(217,72),(217,74),(78,63),(62,62)], [67,243], 111, 15)
        case "subaru-impreza-sedan": ([(75,48),(92,40),(118,34),(155,35),(171,38),(219,64),(221,68),(99,60),(77,57)], [71,244], 109, 15)
        default: ([], [], 0, 0)
        }
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 314, y: size.height / 134)
            let geometry = detail
            if appearance.wheelDesignID == "sport", let name = appearance.sportRimAsset, let rim = Self.sportRims[name] {
                let radius = geometry.rimRadius
                for x in geometry.wheels {
                    context.draw(Image(uiImage: rim), in: CGRect(x: x-radius, y: geometry.axleY-radius, width: radius*2, height: radius*2))
                }
            }
            if appearance.wheelStyleID == "dark" || appearance.wheelStyleID == "bronze" {
                let colour: Color = appearance.wheelStyleID == "dark" ? .black : Color(red: 0.55, green: 0.35, blue: 0.12)
                for x in geometry.wheels {
                    let r = geometry.rimRadius
                    context.fill(Path(ellipseIn: CGRect(x: x-r, y: geometry.axleY-r, width: 2*r, height: 2*r)), with: .color(colour.opacity(0.65)))
                }
            }
            if appearance.glassTintID == "medium" || appearance.glassTintID == "dark" {
                var glass = Path()
                for (i,v) in geometry.glass.enumerated() {
                    let vertex = CGPoint(x: v.0, y: v.1)
                    if i == 0 { glass.move(to: vertex) } else { glass.addLine(to: vertex) }
                }
                glass.closeSubpath()
                context.fill(glass, with: .color(.black.opacity(appearance.glassTintID == "dark" ? 0.65 : 0.32)))
            }
            if appearance.bonnetStripe == true {
                var stripe = Path()
                stripe.move(to: CGPoint(x: mounts.windscreenFoot+8, y: mounts.roofY+31))
                stripe.addQuadCurve(to: CGPoint(x: 278, y: mounts.roofY+39), control: CGPoint(x: 255,y: mounts.roofY+32))
                context.stroke(stripe, with: .color(.black.opacity(0.8)), lineWidth: 2)
            }
        }
    }
}

private struct VehicleAccessoryProfileLayer: View {
    let accessory: VehicleAccessory
    let profile: ProfileAccessoryLandmarks
    var hasRack = false
    var hasBasket = false

    private var mount: CGRect {
        let left = profile.roof.lowerBound
        let right = profile.roof.upperBound
        let span = right - left
        let roof = profile.roofY
        let sill = profile.sillY
        switch accessory {
        case .roofRack:
            return CGRect(x: left-3, y: roof-8, width: span+6, height: 10)
        case .roofBasket:
            return CGRect(x: left-7, y: roof-(hasRack ? 19 : 13), width: span+14, height: 15)
        case .awning:
            return CGRect(x: left-1, y: roof-2, width: span+7, height: 8)
        case .lightBar:
            return CGRect(x: right-(hasBasket ? 13 : 29), y: roof-(hasBasket ? 15 : 8), width: 36, height: 9)
        case .towHitch:
            return CGRect(x: profile.rearX-14, y: sill-10, width: 23, height: 14)
        case .sideSteps:
            return CGRect(x: profile.step.lowerBound, y: sill-3, width: profile.step.upperBound-profile.step.lowerBound, height: 8)
        case .bullBar:
            return CGRect(x: profile.nose-15, y: sill-38, width: 25, height: 37)
        case .snorkel:
            return CGRect(x: right+2, y: roof-6, width: profile.windscreenFoot-right+12, height: sill-roof-24)
        case .surfboard:
            return CGRect(x: left-21, y: roof-(hasBasket ? 25 : 13), width: span+43, height: 10)
        case .spareCover:
            return CGRect(x: 47, y: 52, width: 16, height: 44)
        case .spoiler:
            switch profile.artworkKey {
            case "commodore-vf-sedan": return CGRect(x: 18, y: 63, width: 33, height: 6)
            case "hyundai-i30": return CGRect(x: 36, y: profile.roofY, width: 27, height: 8)
            case "commodore-vf-wagon": return CGRect(x: 30, y: 44, width: 28, height: 8)
            default: return CGRect(x: 37, y: 27, width: 25, height: 8)
            }
        case .canopy:
            return CGRect(x: 26, y: 27, width: 78, height: 37)
        case .drivingLights:
            return CGRect(x: profile.nose-3, y: sill-34, width: 9, height: 15)
        case .roofBox:
            return CGRect(x: left-23, y: roof-(hasRack ? 23 : 17), width: span+53, height: 19)
        case .kayak:
            return CGRect(x: left-35, y: roof-(hasRack ? 19 : 13), width: span+80, height: 14)
        case .mirrorCaps, .towingMirrors:
            let extended = accessory == .towingMirrors
            return CGRect(x: profile.windscreenFoot-(extended ? 29 : 25), y: roof+24,
                          width: extended ? 22 : 14, height: extended ? 15 : 8)
        case .rearLadder, .spareWheel:
            return .zero
        }
    }

    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 5 * 1024 * 1024
        return cache
    }()

    private var partImage: UIImage? {
        let name = "gear-" + profile.artworkKey + "-" + accessory.rawValue
        if let cached = Self.images.object(forKey: name as NSString) { return cached }
        guard let url = VehicleArtworkImages.resource(name, extension: "webp"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        Self.images.setObject(image, forKey: name as NSString, cost: Int(image.size.width * image.size.height) * 4)
        return image
    }

    var body: some View {
        Canvas { context, size in
            guard let partImage else { return }
            context.scaleBy(x: size.width / 314, y: size.height / 134)
            let slopedBed = profile.artworkKey == "cybertruck" && (accessory == .lightBar || accessory == .roofBasket)
            if accessory == .roofRack || (accessory == .roofBasket && !hasRack) || accessory == .awning || slopedBed {
                let rise = profile.roofFeet.front - profile.roofFeet.rear
                let tilt = atan2(rise, profile.roof.upperBound - profile.roof.lowerBound)
                let pivotX = profile.roof.lowerBound
                context.translateBy(x: pivotX, y: mount.maxY)
                context.rotate(by: .radians(tilt))
                context.translateBy(x: -pivotX, y: -mount.maxY)
            }
            context.draw(Image(uiImage: partImage), in: mount)
        }
    }
}

#endif
