import XCTest
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import FuelReports

final class ReceiptOCRTests: XCTestCase {
    func testRecognisesSyntheticReceiptImageOnDevice() async throws {
        let width = 980, height = 480
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 54, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ]
        for (index, label) in ["FUEL RECEIPT", "LITRES: 24.50", "195.0 c/L", "TOTAL $47.78"].enumerated() {
            context.textPosition = CGPoint(x: 35, y: 380 - index * 90)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: label, attributes: attributes)), context)
        }
        let image = try XCTUnwrap(context.makeImage())
        let bytes = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let text = try await ReceiptOCR.lines(in: [bytes as Data])
        let proposal = ReceiptReading(lines: text)
        XCTAssertEqual(proposal.litres, 24.5, text.joined(separator: "\n"))
        XCTAssertEqual(proposal.centsPerLitre, 195, text.joined(separator: "\n"))
        XCTAssertEqual(proposal.total, 47.78, text.joined(separator: "\n"))
    }
}
