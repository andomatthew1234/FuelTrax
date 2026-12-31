import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision
import FuelIntegrations

enum VehiclePhotoError: LocalizedError {
    case unreadable, noSubject, encoding
    var errorDescription: String? {
        switch self {
        case .unreadable: "This photo couldn’t be opened. Choose another image."
        case .noSubject: "A clear subject couldn’t be separated. You can use the original photo."
        case .encoding: "The photo couldn’t be saved. Try again."
        }
    }
}

struct VehiclePhotoCrop {
    static let aspect: CGFloat = 1.65
    var center = CGPoint(x: 0.5, y: 0.5)
    var zoom: CGFloat = 1

    func rect(in image: CGSize) -> CGRect {
        let width = min(image.width, image.height * Self.aspect) / min(4, max(1, zoom))
        let height = width / Self.aspect
        let x = min(max(0, center.x * image.width - width / 2), image.width - width)
        let y = min(max(0, center.y * image.height - height / 2), image.height - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    mutating func clamp(in image: CGSize) {
        let rect = rect(in: image)
        center = CGPoint(x: rect.midX / image.width, y: rect.midY / image.height)
    }
}

enum VehiclePhotoProcessing {
    static func decode(_ data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = VehicleArtworkImages.sampled(source, limit: 2000) else { throw VehiclePhotoError.unreadable }
        return image
    }

    static func foreground(_ image: CGImage) throws -> CGImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { throw VehiclePhotoError.noSubject }
        let buffer = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
        let result = CIImage(cvPixelBuffer: buffer)
        guard let rendered = CIContext(options: [.cacheIntermediates: false]).createCGImage(result, from: result.extent) else {
            throw VehiclePhotoError.noSubject
        }
        return rendered
    }

    static func save(_ image: CGImage, crop: VehiclePhotoCrop) throws -> String {
        let sourceSize = CGSize(width: image.width, height: image.height)
        let bounds = CGRect(origin: .zero, size: sourceSize)
        guard let cropped = image.cropping(to: crop.rect(in: sourceSize).integral.intersection(bounds)) else {
            throw VehiclePhotoError.encoding
        }
        func encoded(width limit: Int) throws -> Data {
            let width = min(cropped.width, limit)
            let height = max(1, Int((Double(width) * Double(cropped.height) / Double(cropped.width)).rounded()))
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw VehiclePhotoError.encoding }
            context.interpolationQuality = .high
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
            let data = NSMutableData()
            guard let scaled = context.makeImage(), let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
                throw VehiclePhotoError.encoding
            }
            CGImageDestinationAddImage(output, scaled, nil)
            guard CGImageDestinationFinalize(output) else { throw VehiclePhotoError.encoding }
            return data as Data
        }
        return try VehiclePhotoFiles.save(image: encoded(width: 1080), thumbnail: encoded(width: 192))
    }
}
