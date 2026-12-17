// Ported unchanged from FashionAtelier-Fixed 3 (Features/Inspiration/SubjectExtractor.swift).
// Only clashing helper names carry an Insp prefix so both apps keep their own look.
import UIKit
import Vision
import CoreImage

enum SubjectExtractorError: LocalizedError {
    case noImage
    case noSubject
    case unsupported

    var errorDescription: String? {
        switch self {
        case .noImage: return "The image couldn't be read."
        case .noSubject: return "No clear subject was found. Try cropping closer to the element first."
        case .unsupported: return "Background removal needs a real iPad or iPhone (it doesn't run in the Simulator)."
        }
    }
}

/// Uses Apple's Vision foreground-instance mask (iOS 17+) to lift the subject off its background.
enum SubjectExtractor {
    static func removeBackground(from image: UIImage) async throws -> UIImage {
        return try await Task.detached(priority: .userInitiated) { () -> UIImage in
            let upright = image.normalized(maxDimension: 2048)
            guard let cgImage = upright.cgImage else { throw SubjectExtractorError.noImage }
            #if targetEnvironment(simulator)
            throw SubjectExtractorError.unsupported
            #else
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
                throw SubjectExtractorError.noSubject
            }
            let buffer = try observation.generateMaskedImage(
                ofInstances: observation.allInstances,
                from: handler,
                croppedToInstancesExtent: true
            )
            let ciImage = CIImage(cvPixelBuffer: buffer)
            let context = CIContext(options: nil)
            guard let output = context.createCGImage(ciImage, from: ciImage.extent) else {
                throw SubjectExtractorError.noSubject
            }
            return UIImage(cgImage: output)
            #endif
        }.value
    }
}
