import SwiftUI
import FuelCore
import FuelIntegrations

enum VehicleArtworkStyle { case thumbnail, hero }

struct VehicleArtwork: View {
    let appearance: VehicleAppearance?
    let size: CGFloat
    let style: VehicleArtworkStyle
    let baseOnly: Bool
    @State private var loaded: (VehicleAppearance, UIImage?)?

    private var imageKey: VehicleAppearance? { appearance }

    init(vehicle: Vehicle?, size: CGFloat, style: VehicleArtworkStyle = .thumbnail, baseOnly: Bool = false) {
        self.init(appearance: vehicle?.appearance, size: size, style: style, baseOnly: baseOnly)
    }

    init(appearance: VehicleAppearance?, size: CGFloat, style: VehicleArtworkStyle = .thumbnail, baseOnly: Bool = false) {
        self.appearance = appearance
        self.size = size
        self.style = style
        self.baseOnly = baseOnly
    }

    var body: some View {
        Group {
            if let picture {
                Image(uiImage: picture).renderingMode(.original).resizable().scaledToFit()
            } else {
                Image(systemName: appearance?.presetID == nil ? "car.side.fill" : "suv.side.fill")
                    .resizable().aspectRatio(contentMode: .fit)
                    .foregroundStyle(.secondary)
                    .padding(size * (style == .hero ? 0.22 : 0.10))
            }
        }
        .frame(width: style == .thumbnail ? size : nil, height: size)
        .frame(maxWidth: style == .hero ? .infinity : nil)
        .accessibilityHidden(true)
        .task(id: imageKey) {
            guard style == .hero, let appearance, let imageKey else { return }
            let image = await Task.detached(priority: .userInitiated) {
                VehicleArtworkImages.image(for: appearance, thumbnail: false)
            }.value
            if !Task.isCancelled { loaded = (imageKey, image.map { baseOnly ? $0 : SavedVehicleArtwork.image(base: $0, appearance: appearance, thumbnail: false) }) }
        }
    }

    private var picture: UIImage? {
        guard let appearance else { return nil }
        if style == .hero, let loaded, loaded.0 == imageKey, let full = loaded.1 { return full }
        return baseOnly ? VehicleArtworkImages.thumbnail(for: appearance) : SavedVehicleArtwork.thumbnail(for: appearance)
    }
}

/// Places both pieces of studio artwork by their hitch points, with the vehicle in front.
struct TowingConvoyArtwork: View {
    let vehicle: Vehicle?
    let height: CGFloat
    var width: CGFloat? = nil
    var trailer: TowVisualStyle? = nil

    var body: some View {
        let style = trailer ?? vehicle?.appearance.towVisualStyle ?? .caravan
        let prado = vehicle?.appearance.isPrado == true
        let key = "towing-" + (prado ? "prado-" : "profile-") + style.rawValue
        let availableWidth = width ?? height * 1.65
        let illustration = vehicle?.appearance
        let compact = width == nil
        ZStack {
            if let image = TowBodyArtwork.images[key] {
                // Coordinates are relative to a vehicle one unit wide.
                let carHeight: CGFloat = prado ? 660.0 / 1152 : 134.0 / 314
                let car = CGRect(x: 0, y: 0, width: 1, height: carHeight)
                let hitch = CGPoint(x: prado ? 0.91 : 0.06, y: carHeight * (prado ? 0.67 : 0.82))
                let fit = TowArtworkFit(style: style, prado: prado)
                let trailerWidth = fit.width
                let trailerHeight = trailerWidth * image.size.height / image.size.width
                let tongueY = fit.hitchHeight
                let towed = CGRect(x: hitch.x - trailerWidth * (prado ? 0.02 : 0.98),
                                   y: hitch.y - trailerHeight * tongueY,
                                   width: trailerWidth, height: trailerHeight)
                let bounds = car.union(towed)
                let scale = min(availableWidth / bounds.width, height / bounds.height) * (compact ? 1 : 0.94)
                TowBodyArtwork(style: style, prado: prado, paint: illustration?.towPaint, rim: illustration?.towRim)
                    .frame(width: towed.width * scale, height: towed.height * scale)
                    .offset(x: (towed.midX - bounds.midX) * scale, y: (towed.midY - bounds.midY) * scale)
                VehicleArtwork(appearance: illustration, size: compact ? scale : car.height * scale,
                               style: compact ? .thumbnail : .hero)
                    .frame(width: scale, height: car.height * scale)
                    .offset(x: (car.midX - bounds.midX) * scale, y: (car.midY - bounds.midY) * scale)
            } else {
                VehicleArtwork(appearance: illustration, size: height, style: .hero)
            }
        }
        .frame(width: availableWidth, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(vehicle?.name ?? "Vehicle") towing \(style.title)")
    }
}

struct TowBodyArtwork: View {
    let style: TowVisualStyle
    let prado: Bool
    var paint: TowPaint?
    var rim: TowRim?

    static let images: [String: UIImage] = {
        var images: [String: UIImage] = [:]
        for angle in ["prado", "profile"] {
            for style in TowVisualStyle.allCases {
                let key = "towing-" + angle + "-" + style.rawValue
                for resource in [key, key + "-paint"] {
                    if let url = VehicleArtworkImages.resource(resource, extension: "webp") {
                        images[resource] = UIImage(contentsOfFile: url.path)
                    }
                }
            }
        }
        return images
    }()

    var body: some View {
        let key = "towing-" + (prado ? "prado-" : "profile-") + style.rawValue
        if let image = Self.images[key] {
            let fit = TowArtworkFit(style: style, prado: prado)
            ZStack {
                Image(uiImage: image).resizable().interpolation(.high)
                if let paint = paint, paint != .factory, let panels = Self.images[key + "-paint"] {
                    Image(uiImage: panels).resizable().interpolation(.high).colorMultiply(paint.bodyColour)
                }
                if let rim = rim, rim != .factory {
                    TowWheelFaces(fit: fit, rim: rim)
                }
            }
            .aspectRatio(image.size.width / image.size.height, contentMode: .fit)
        }
    }
}

extension TowPaint {
    var bodyColour: Color {
        switch self {
        case .factory: .white
        case .charcoal: Color(red: 0.32, green: 0.34, blue: 0.36)
        case .sand: Color(red: 0.87, green: 0.73, blue: 0.53)
        case .eucalyptus: Color(red: 0.44, green: 0.62, blue: 0.51)
        case .blue: Color(red: 0.33, green: 0.53, blue: 0.75)
        }
    }
}

/// Wheel face measurements on a 300 × 110 reference grid for each cropped studio angle.
private struct TowArtworkFit {
    let width: CGFloat
    let hitchHeight: CGFloat
    let hubs: [CGPoint]
    let radius: CGSize

    init(style: TowVisualStyle, prado: Bool) {
        let fit: (CGFloat, CGFloat, [CGPoint], CGSize) = switch (style, prado) {
        case (.boxTrailer, false): (0.65, 0.42, [.init(x: 102, y: 76)], .init(width: 12, height: 21))
        case (.boxTrailer, true): (0.65, 0.69, [.init(x: 246, y: 72)], .init(width: 10, height: 18))
        case (.cageTrailer, false): (0.76, 0.60, [.init(x: 104, y: 85)], .init(width: 14, height: 14))
        case (.cageTrailer, true): (0.76, 0.76, [.init(x: 251, y: 85)], .init(width: 10, height: 15))
        case (.enclosedTrailer, false): (0.80, 0.73, [.init(x: 108, y: 90)], .init(width: 12, height: 13))
        case (.enclosedTrailer, true): (0.80, 0.79, [.init(x: 237, y: 87)], .init(width: 10, height: 11))
        case (.caravan, false): (1.02, 0.80, [.init(x: 81, y: 95), .init(x: 114, y: 95)], .init(width: 8, height: 9))
        case (.caravan, true): (1.02, 0.81, [.init(x: 212, y: 87), .init(x: 232, y: 85)], .init(width: 6, height: 9))
        case (.popTop, false): (0.91, 0.74, [.init(x: 111, y: 94)], .init(width: 12, height: 10))
        case (.popTop, true): (0.91, 0.79, [.init(x: 226, y: 92)], .init(width: 9, height: 10))
        case (.teardrop, false): (0.63, 0.70, [.init(x: 91, y: 89)], .init(width: 16, height: 13))
        case (.teardrop, true): (0.63, 0.85, [.init(x: 250, y: 89)], .init(width: 12, height: 13))
        case (.offRoad, false): (0.97, 0.70, [.init(x: 95, y: 92)], .init(width: 11, height: 10))
        case (.offRoad, true): (0.97, 0.78, [.init(x: 246, y: 86)], .init(width: 8, height: 10))
        case (.family, false): (1.23, 0.80, [.init(x: 101, y: 96), .init(x: 125, y: 96)], .init(width: 7, height: 9))
        case (.family, true): (1.23, 0.81, [.init(x: 213, y: 94), .init(x: 232, y: 92)], .init(width: 6, height: 9))
        }
        (width, hitchHeight, hubs, radius) = fit
    }
}

private struct TowWheelFaces: View {
    let fit: TowArtworkFit
    let rim: TowRim

    var body: some View {
        Canvas { context, size in
            for hub in fit.hubs {
                var wheel = context
                wheel.scaleBy(x: size.width / 300, y: size.height / 110)
                wheel.translateBy(x: hub.x, y: hub.y)
                wheel.scaleBy(x: fit.radius.width, y: fit.radius.height)
                let disc = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
                wheel.fill(disc, with: .color(.init(white: rim == .steel ? 0.25 : 0.12)))
                wheel.stroke(disc, with: .color(.init(white: 0.66)), lineWidth: 0.09)
                let count = rim == .steel ? 8 : 5
                for _ in 0..<count {
                    if rim == .steel {
                        wheel.fill(Path(ellipseIn: CGRect(x: -0.13, y: -0.80, width: 0.26, height: 0.3)), with: .color(.black))
                    } else {
                        var spoke = Path()
                        spoke.move(to: CGPoint(x: -0.15, y: 0))
                        spoke.addLine(to: CGPoint(x: -0.22, y: -0.94))
                        spoke.addLine(to: CGPoint(x: 0.04, y: -0.94))
                        spoke.addLine(to: CGPoint(x: 0.18, y: 0))
                        spoke.closeSubpath()
                        wheel.fill(spoke, with: .color(.init(white: 0.76)))
                    }
                    wheel.rotate(by: .degrees(360 / Double(count)))
                }
                wheel.fill(Path(ellipseIn: CGRect(x: -0.23, y: -0.23, width: 0.46, height: 0.46)), with: .color(.gray))
            }
        }
    }
}
