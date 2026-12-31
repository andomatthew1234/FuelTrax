import SwiftUI
import UniformTypeIdentifiers

/// Fixed print layout, rendered without changing the user's interface or text size.
struct ShareableTripReceipt: View {
    let receipt: ReceiptSummary
    var body: some View {
        SignatureTripReceipt(receipt: receipt)
            .frame(width: 380)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.colorScheme, .light)
    }

    @MainActor func image() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// Rendering happens only when a system activity requests the image.
struct SharedReceiptImage: Transferable {
    let receipt: ReceiptSummary

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            try await MainActor.run {
                guard let data = ShareableTripReceipt(receipt: item.receipt).image()?.pngData() else {
                    throw CocoaError(.fileWriteUnknown)
                }
                return data
            }
        }
        .suggestedFileName("FuelTrax trip receipt.png")
    }
}
