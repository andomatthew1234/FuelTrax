import CoreGraphics
import Foundation

/// The first PDF page is the painted body. The second carries the original profile's
/// glazing, highlights, wheels and trim so those details retain their colours on every finish.
enum CatalogVehicleArtwork {
    static func render(key: String, paint: UInt32, width: Int) -> CGImage? {
        guard width > 0,
              let url = Bundle.module.url(forResource: "profile-" + key, withExtension: "pdf", subdirectory: "VehicleArtwork"),
              let document = CGPDFDocument(url as CFURL),
              let body = document.page(at: 1), let details = document.page(at: 2) else { return nil }
        let bounds = body.getBoxRect(.mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = CGFloat(width) / bounds.width
        let height = Int(ceil(bounds.height * scale))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.drawPDFPage(body)
        context.setBlendMode(.sourceIn)
        context.setFillColor(red: CGFloat((paint >> 16) & 255) / 255,
                             green: CGFloat((paint >> 8) & 255) / 255,
                             blue: CGFloat(paint & 255) / 255, alpha: 1)
        context.fill(bounds)
        context.setBlendMode(.normal)
        context.drawPDFPage(details)
        return context.makeImage()
    }
}
