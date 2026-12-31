import Foundation
import ImageIO
import XCTest
import FuelCore
@testable import FuelIntegrations

final class VehicleArtworkResourceTests: XCTestCase {
    func testCatalogueProfilesRenderAtBothSizesAndRespondToPaint() throws {
        let keys = Set(VehiclePresetRegistry.all.compactMap(\.artworkKey))
        var silhouettes = Set<Data>()
        XCTAssertFalse(keys.isEmpty)
        for key in keys {
            for width in [192, 1100] {
                let blue = try XCTUnwrap(CatalogVehicleArtwork.render(key: key, paint: 0x234A79, width: width), key)
                let gold = try XCTUnwrap(CatalogVehicleArtwork.render(key: key, paint: 0xD8B058, width: width), key)
                XCTAssertEqual(blue.width, width, key)
                let bluePixels = try XCTUnwrap(blue.dataProvider?.data, key) as Data
                let goldPixels = try XCTUnwrap(gold.dataProvider?.data, key) as Data
                XCTAssertNotEqual(bluePixels, goldPixels, key)
                XCTAssertEqual(bluePixels.prefix(4), Data(repeating: 0, count: 4), "Expected a transparent corner in \(key)")
                if width == 192 {
                    XCTAssertTrue(silhouettes.insert(bluePixels).inserted, "Duplicate profile artwork for \(key)")
                }
            }
        }
    }

    func testEveryPradoFinishShipsDistinctTransparentHeroAndThumbnail() throws {
        let paints = VehiclePresetRegistry.prado250.paints
        for (suffix, width, height) in [("hero", 1152, 660), ("thumb", 192, 110)] {
            var files = Set<Data>()
            for paint in paints {
                let name = "\(paint.renderAssetName)-\(suffix)"
                let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "webp",
                                                         subdirectory: "VehicleArtwork"), name)
                let bytes = try Data(contentsOf: url)
                let source = try XCTUnwrap(CGImageSourceCreateWithData(bytes as CFData, nil), name)
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), name)
                XCTAssertEqual(image.width, width, name)
                XCTAssertEqual(image.height, height, name)
                XCTAssertTrue([.premultipliedLast, .premultipliedFirst, .first, .last].contains(image.alphaInfo), name)
                XCTAssertTrue(files.insert(bytes).inserted, "Duplicate artwork for \(name)")
            }
        }
    }
}
