import FuelCore
@testable import FuelIntegrations
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import FuelTrax

private final class OfflineVehicleURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var requests = [URL]()

    static func takeRequests() -> [URL] {
        lock.withLock {
            defer { requests.removeAll() }
            return requests
        }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let scheme = request.url?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if let url = request.url { Self.lock.withLock { Self.requests.append(url) } }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}

final class VehiclePhotoTests: XCTestCase {
    private func context(width: Int, height: Int) throws -> CGContext {
        try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
    }

    private func twoColorImage(width: Int = 1600, height: Int = 1000) throws -> CGImage {
        let ctx = try context(width: width, height: height)
        ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        return try XCTUnwrap(ctx.makeImage())
    }

    private func pngURL(id: String, thumbnail: Bool) throws -> URL {
        try XCTUnwrap(VehiclePhotoFiles.url(id: id, thumbnail: thumbnail))
    }

    private func savedImage(id: String, thumbnail: Bool) throws -> CGImage {
        let url = try pngURL(id: id, thumbnail: thumbnail)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        XCTAssertNil(props[kCGImagePropertyGPSDictionary as String])
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifDateTimeOriginal as String])
        XCTAssertNil(exif?[kCGImagePropertyExifUserComment as String])
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func redAndBlue(_ image: CGImage, x: Int, y: Int) throws -> (Int, Int) {
        let pixel = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        let ctx = try context(width: 1, height: 1)
        ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let bytes = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
        return (Int(bytes[0]), Int(bytes[2]))
    }

    private func assertFiles(_ id: String, exist: Bool, file: StaticString = #filePath, line: UInt = #line) throws {
        for thumbnail in [false, true] {
            let url = try pngURL(id: id, thumbnail: thumbnail)
            XCTAssertEqual(FileManager.default.fileExists(atPath: url.path), exist, file: file, line: line)
        }
    }

    func testCropClampsBothAxesAndZoomForPortraitAndLandscape() {
        for size in [CGSize(width: 600, height: 1800), CGSize(width: 1800, height: 600)] {
            let maxWidth = min(size.width, size.height * VehiclePhotoCrop.aspect)
            for zoom: CGFloat in [-2, 1, 2, 4, 15] {
                for center in [CGPoint(x: -2, y: -2), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 3, y: 3)] {
                    var crop = VehiclePhotoCrop(center: center, zoom: zoom)
                    let rect = crop.rect(in: size)
                    XCTAssertEqual(rect.width, maxWidth / min(4, max(1, zoom)), accuracy: 0.001)
                    XCTAssertEqual(rect.width / rect.height, VehiclePhotoCrop.aspect, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(rect.minX, -0.0001)
                    XCTAssertGreaterThanOrEqual(rect.minY, -0.0001)
                    XCTAssertLessThanOrEqual(rect.maxX, size.width + 0.0001)
                    XCTAssertLessThanOrEqual(rect.maxY, size.height + 0.0001)
                    crop.clamp(in: size)
                    XCTAssertEqual(crop.center.x, rect.midX / size.width, accuracy: 0.0001)
                    XCTAssertEqual(crop.center.y, rect.midY / size.height, accuracy: 0.0001)
                }
            }
        }
    }

    func testDecodeAppliesCameraOrientationAndPixelLimit() throws {
        let original = try twoColorImage(width: 3000, height: 1800)
        let jpeg = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImageDestinationLossyCompressionQuality: 0.95,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.81, kCGImagePropertyGPSLatitudeRef: "S"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Private fixture location"]
        ]
        CGImageDestinationAddImage(destination, original, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let portrait = try VehiclePhotoProcessing.decode(jpeg as Data)
        XCTAssertEqual(portrait.width, 1200)
        XCTAssertEqual(portrait.height, 2000)
        let top = try redAndBlue(portrait, x: portrait.width / 2, y: portrait.height / 4)
        let bottom = try redAndBlue(portrait, x: portrait.width / 2, y: portrait.height * 3 / 4)
        XCTAssertGreaterThan(top.0, top.1 + 100)
        XCTAssertGreaterThan(bottom.1, bottom.0 + 100)
        let id = try VehiclePhotoProcessing.save(portrait, crop: VehiclePhotoCrop())
        defer { VehiclePhotoFiles.remove(id: id) }
        _ = try savedImage(id: id, thumbnail: false)
        _ = try savedImage(id: id, thumbnail: true)
        XCTAssertThrowsError(try VehiclePhotoProcessing.decode(Data([0, 7, 255])))
    }

    func testSaveWritesBoundedLocalImagesAndCacheEvictsOnRemoval() throws {
        let original = try twoColorImage()
        let id = try VehiclePhotoProcessing.save(original, crop: VehiclePhotoCrop())
        defer { VehiclePhotoFiles.remove(id: id) }
        XCTAssertNotNil(UUID(uuidString: id))
        let hero = try savedImage(id: id, thumbnail: false)
        let thumb = try savedImage(id: id, thumbnail: true)
        XCTAssertEqual(hero.width, 1080)
        XCTAssertEqual(thumb.width, 192)
        XCTAssertEqual(Double(hero.width) / Double(hero.height), Double(VehiclePhotoCrop.aspect), accuracy: 0.01)
        XCTAssertEqual(Double(thumb.width) / Double(thumb.height), Double(VehiclePhotoCrop.aspect), accuracy: 0.02)

        let appearance = VehicleAppearance(photoID: id)
        let cached = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: appearance))
        XCTAssertTrue(cached === VehicleArtworkImages.thumbnail(for: appearance))
        XCTAssertNotNil(VehicleArtworkImages.image(for: appearance, thumbnail: false))
        VehiclePhotoFiles.remove(id: id)
        try assertFiles(id, exist: false)
        XCTAssertNil(VehicleArtworkImages.thumbnail(for: appearance))
        XCTAssertNil(VehicleArtworkImages.image(for: appearance, thumbnail: false))
        XCTAssertNil(VehiclePhotoFiles.url(id: "../other-file", thumbnail: false))
    }

    @MainActor
    func testOfflineVehicleGalleryAndSavedPhotoReloadFromDisk() async throws {
        let blocker = OfflineVehicleURLProtocol.self
        XCTAssertTrue(URLProtocol.registerClass(blocker))
        defer { URLProtocol.unregisterClass(blocker) }
        _ = blocker.takeRequests()

        // Verify the test interceptor itself can record and reject an HTTP load.
        let probe = try XCTUnwrap(URL(string: "https://fueltrax-offline.invalid/probe"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [blocker]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        do {
            _ = try await session.data(from: probe)
            XCTFail("The offline probe unexpectedly succeeded")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }
        XCTAssertEqual(blocker.takeRequests(), [probe])
        defer { XCTAssertEqual(blocker.takeRequests(), [], "Vehicle identity attempted an HTTP request") }

        VehicleArtworkImages.evictPhotos()
        let preset = VehiclePresetRegistry.prado250
        let paints = preset.availablePaints(for: "Altitude")
        XCTAssertEqual(paints.count, 8)
        for paint in paints {
            let appearance = VehicleAppearance(presetID: preset.id, trimID: "Altitude", paintID: paint.id)
            let hero = try XCTUnwrap(VehicleArtworkImages.image(for: appearance, thumbnail: false)?.cgImage, paint.id)
            let thumb = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: appearance)?.cgImage, paint.id)
            XCTAssertEqual(hero.width, 1100, paint.id)
            XCTAssertEqual(Double(hero.height), 630, accuracy: 1, paint.id)
            XCTAssertEqual(thumb.width, 192, paint.id)
            XCTAssertEqual(thumb.height, 110, paint.id)
        }

        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let importData = try XCTUnwrap(UIImage(cgImage: try twoColorImage()).pngData())
        let decoded = try VehiclePhotoProcessing.decode(importData)
        let id = try VehiclePhotoProcessing.save(decoded, crop: VehiclePhotoCrop())
        defer { VehiclePhotoFiles.remove(id: id) }
        var vehicle = Vehicle(name: "Offline photo", average: 8)
        vehicle.appearance.photoID = id
        XCTAssertTrue(GarageStore(demo: false, directory: directory).save(vehicle))
        let warm = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: vehicle.appearance))

        VehicleArtworkImages.evictPhotos()
        let store = GarageStore(demo: false, directory: directory)
        let restored = try XCTUnwrap(store.vehicle(vehicle.id)?.appearance)
        XCTAssertEqual(restored.photoID, id)
        let hero = try XCTUnwrap(VehicleArtworkImages.image(for: restored, thumbnail: false)?.cgImage)
        let thumb = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: restored))
        XCTAssertFalse(warm === thumb)
        XCTAssertEqual(hero.width, 1080)
        XCTAssertEqual(Double(hero.height), 655, accuracy: 1)
        let small = try XCTUnwrap(thumb.cgImage)
        XCTAssertEqual(small.width, 192)
        XCTAssertEqual(Double(small.height), 116, accuracy: 1)
        let (leftRed, leftBlue) = try redAndBlue(hero, x: hero.width / 4, y: hero.height / 2)
        XCTAssertGreaterThan(leftRed, leftBlue + 100)
    }

    func testSavedCropUsesSelectedPositionOnBothImageSizes() throws {
        let original = try twoColorImage()
        for (x, red) in [(0.05, true), (0.95, false)] {
            let crop = VehiclePhotoCrop(center: CGPoint(x: x, y: 0.5), zoom: 4)
            let id = try VehiclePhotoProcessing.save(original, crop: crop)
            defer { VehiclePhotoFiles.remove(id: id) }
            for thumbnail in [false, true] {
                let image = try savedImage(id: id, thumbnail: thumbnail)
                let (r, b) = try redAndBlue(image, x: image.width / 2, y: image.height / 2)
                XCTAssertTrue(red ? r > b + 100 : b > r + 100)
            }
        }
    }

    func testMissingPhotoRestoresSelectedPaintAndUnknownPresetUsesGenericFallback() throws {
        let render = VehicleAppearance.prado
        let unknown = VehicleAppearance(presetID: "unsupported-future-model", photoID: UUID().uuidString)
        XCTAssertNil(VehicleArtworkImages.image(for: unknown, thumbnail: false))
        XCTAssertNil(VehicleArtworkImages.thumbnail(for: unknown))

        var edited = render
        let id = try VehiclePhotoProcessing.save(try twoColorImage(), crop: VehiclePhotoCrop())
        defer { VehiclePhotoFiles.remove(id: id) }
        edited.photoID = id
        let originalThumb = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: render)?.pngData())
        let customThumb = try XCTUnwrap(VehicleArtworkImages.thumbnail(for: edited)?.pngData())
        XCTAssertNotEqual(customThumb, originalThumb)
        VehiclePhotoFiles.remove(id: id)
        XCTAssertEqual(VehicleArtworkImages.thumbnail(for: edited)?.pngData(), originalThumb)
        edited.photoID = nil
        XCTAssertEqual(VehicleArtworkImages.thumbnail(for: edited)?.pngData(), originalThumb)
    }

    func testCancellingDraftDeletesImportsAndCommittingKeepsOnlySelectedPhoto() throws {
        let original = try twoColorImage(width: 100, height: 80)
        var ids = [String]()
        defer { for id in ids { VehiclePhotoFiles.remove(id: id) } }
        for _ in 0..<3 {
            ids.append(try VehiclePhotoProcessing.save(original, crop: VehiclePhotoCrop()))
        }
        var cancelled: VehiclePhotoDraft? = VehiclePhotoDraft()
        cancelled?.created.insert(ids[0])
        cancelled = nil
        try assertFiles(ids[0], exist: false)

        var committed: VehiclePhotoDraft? = VehiclePhotoDraft()
        committed?.created.formUnion(ids[1...2])
        committed?.commit(ids[2])
        committed = nil
        try assertFiles(ids[1], exist: false)
        try assertFiles(ids[2], exist: true)
    }

    @MainActor
    func testResetReleasesDemoPhotoAndPreservesArchivedSiblingReference() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try twoColorImage(width: 100, height: 80)
        let shared = try VehiclePhotoProcessing.save(original, crop: VehiclePhotoCrop())
        let demoOnly = try VehiclePhotoProcessing.save(original, crop: VehiclePhotoCrop())
        defer {
            VehiclePhotoFiles.remove(id: shared)
            VehiclePhotoFiles.remove(id: demoOnly)
        }
        let demo = GarageStore(demo: true, directory: directory)
        let real = GarageStore(demo: false, directory: directory)
        var archived = Vehicle(name: "Archived", average: 8)
        archived.archived = true
        archived.appearance.photoID = shared
        XCTAssertTrue(real.save(archived))
        var demoCar = try XCTUnwrap(demo.activeVehicles.first)
        demoCar.appearance.photoID = shared
        XCTAssertTrue(demo.save(demoCar))
        var otherDemoCar = try XCTUnwrap(demo.activeVehicles.first { $0.id != demoCar.id })
        otherDemoCar.appearance.photoID = demoOnly
        XCTAssertTrue(demo.save(otherDemoCar))
        XCTAssertTrue(demo.resetExamples())
        try assertFiles(shared, exist: true)
        try assertFiles(demoOnly, exist: false)
        archived.appearance.photoID = nil
        XCTAssertTrue(real.save(archived))
        try assertFiles(shared, exist: false)
    }

    func testVisionSeparatesBundledPradoOrOriginalRemainsUsableWhenVisionUnavailable() throws {
        let asset = try XCTUnwrap(VehicleArtworkImages.image(for: .prado, thumbnail: false)?.cgImage)
        let canvas = try context(width: 800, height: 600)
        canvas.setFillColor(gray: 0.82, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        let height = 680 * CGFloat(asset.height) / CGFloat(asset.width)
        canvas.draw(asset, in: CGRect(x: 60, y: (600 - height) / 2, width: 680, height: height))
        let scene = try XCTUnwrap(canvas.makeImage())
        let mask: CGImage
        do {
            mask = try VehiclePhotoProcessing.foreground(scene)
        } catch {
            let id = try VehiclePhotoProcessing.save(scene, crop: VehiclePhotoCrop())
            defer { VehiclePhotoFiles.remove(id: id) }
            XCTAssertGreaterThan(try savedImage(id: id, thumbnail: false).width, 0)
            XCTAssertNotNil(VehicleArtworkImages.thumbnail(for: VehicleAppearance(photoID: id)))
            #if targetEnvironment(simulator)
            if error is VehiclePhotoError { throw error }
            let failure = error as NSError
            throw XCTSkip("Original photo saved successfully. Simulator Vision returned \(failure.domain) \(failure.code): \(failure.localizedDescription)")
            #else
            throw error
            #endif
        }
        XCTAssertEqual(mask.width, scene.width)
        XCTAssertEqual(mask.height, scene.height)
        let sampled = try context(width: 100, height: 75)
        sampled.draw(mask, in: CGRect(x: 0, y: 0, width: 100, height: 75))
        let bytes = try XCTUnwrap(sampled.data).assumingMemoryBound(to: UInt8.self)
        var subject = 0
        var background = 0
        for y in 0..<75 {
            for x in 0..<100 {
                let alpha = bytes[y * sampled.bytesPerRow + x * 4 + 3]
                if alpha > 225 { subject += 1 }
                if alpha < 30 { background += 1 }
            }
        }
        XCTAssertGreaterThan(subject, 300)
        XCTAssertGreaterThan(background, 1500)
        let attachment = XCTAttachment(image: UIImage(cgImage: mask))
        attachment.name = "Native Vision Prado cutout"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
