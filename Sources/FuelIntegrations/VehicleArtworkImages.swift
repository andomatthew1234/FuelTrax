#if os(iOS)
import Foundation
import ImageIO
import UIKit
import FuelCore

public enum VehiclePhotoFiles {
    private static func directory(thumbnail: Bool) -> URL {
        let local = URL.applicationSupportDirectory.appending(path: "FuelTrax/VehiclePhotos")
        guard thumbnail else { return local }
        let group = Bundle.main.object(forInfoDictionaryKey: "FuelTraxAppGroup") as? String ?? "group.dev.fueltrax.shared"
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) ?? local
        return container.appending(path: "VehicleThumbnails", directoryHint: .isDirectory)
    }

    public static func url(id: String, thumbnail: Bool) -> URL? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return directory(thumbnail: thumbnail).appending(path: uuid.uuidString + ".png")
    }

    /// IDs are immutable. The caller publishes an ID only after both files have been committed.
    public static func save(image: Data, thumbnail: Data) throws -> String {
        let id = UUID().uuidString
        do {
            for (small, data) in [(false, image), (true, thumbnail)] {
                let folder = directory(thumbnail: small)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: folder.appending(path: id + ".png"),
                               options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            return id
        } catch {
            remove(id: id)
            throw error
        }
    }

    public static func remove(id: String) {
        for small in [false, true] {
            if let url = url(id: id, thumbnail: small) { try? FileManager.default.removeItem(at: url) }
        }
        VehicleArtworkImages.evictPhotos()
    }
}

public enum VehicleArtworkImages {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 14 * 1024 * 1024
        cache.countLimit = 80
        return cache
    }()

    static func evictPhotos() { cache.removeAllObjects() }

    public static func thumbnail(for appearance: VehicleAppearance) -> UIImage? {
        image(for: appearance, thumbnail: true)
    }

    public static func image(for appearance: VehicleAppearance, thumbnail: Bool) -> UIImage? {
        let key = [appearance.presetID, appearance.trimID, appearance.paintID, appearance.photoID,
                   thumbnail ? "thumb" : "hero"].map { $0 ?? "" }.joined(separator: "|") as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let photoURL = appearance.photoID.flatMap { VehiclePhotoFiles.url(id: $0, thumbnail: thumbnail) }
        var candidates = [photoURL].compactMap { $0 }
        if let preset = appearance.preset, let key = preset.artworkKey {
            let paint = appearance.paint ?? preset.availablePaints(for: appearance.trimID).first ?? preset.defaultPaint
            let finish = String(format: "%06X", paint.swatchRGB)
            if let url = resource(key + "-" + finish, extension: "webp") { candidates.append(url) }
        }
        if appearance.preset?.artworkKey == nil, let stem = appearance.renderAssetName,
           let url = resource(stem + (thumbnail ? "-thumb" : "-hero"), extension: "webp") {
            candidates.append(url)
        }
        for url in candidates {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let cg = sampled(source, limit: thumbnail ? 192 : 1100) else { continue }
            let base = UIImage(cgImage: cg)
            let image = appearance.isPrado && url != photoURL
                ? applyingPradoGrade(appearance.trimID, to: base) : base
            // A protected photo may become readable after unlock. Retry it on the next request.
            if photoURL == nil || photoURL == url {
                cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
            }
            return image
        }
        if let preset = appearance.preset, let artworkKey = preset.artworkKey {
            let paint = appearance.paint ?? preset.availablePaints(for: appearance.trimID).first ?? preset.defaultPaint
            if let cg = CatalogVehicleArtwork.render(key: artworkKey, paint: paint.swatchRGB, width: thumbnail ? 192 : 1100) {
                let image = UIImage(cgImage: cg)
                if photoURL == nil {
                    cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
                }
                return image
            }
        }
        return nil
    }

    private static func applyingPradoGrade(_ grade: String?, to base: UIImage) -> UIImage {
        guard let grade, ["GXL", "VX", "Altitude", "Kakadu"].contains(grade),
              let url = resource("prado-grade-" + grade.lowercased(), extension: "webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let overlay = sampled(source, limit: Int(base.size.width)) else { return base }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let bounds = CGRect(origin: .zero, size: base.size)
        return UIGraphicsImageRenderer(size: base.size, format: format).image { _ in
            base.draw(in: bounds)
            UIImage(cgImage: overlay).draw(in: bounds)
        }
    }

    public static func resource(_ name: String, extension ext: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "VehicleArtwork")
    }

    public static func sampled(_ source: CGImageSource, limit: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }
}
#endif
