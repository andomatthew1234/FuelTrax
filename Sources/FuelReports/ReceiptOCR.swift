import Foundation
import Vision

public enum ReceiptOCR {
    public static func lines(in pages: [Data]) async throws -> [String] {
        if #available(iOS 18.0, macOS 15.0, *) {
            var lines: [String] = []
            let request = RecognizeTextRequest()
            for data in pages {
                let observations = try await request.perform(on: data)
                lines += observations.compactMap { $0.topCandidates(1).first?.string }
            }
            return lines
        } else {
            return try await Task.detached(priority: .userInitiated) {
                var lines: [String] = []
                for data in pages {
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    let handler = VNImageRequestHandler(data: data)
                    try handler.perform([request])
                    let observations = request.results ?? []
                    lines += observations.compactMap { $0.topCandidates(1).first?.string }
                }
                return lines
            }.value
        }
    }
}
