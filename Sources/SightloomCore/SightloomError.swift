import Foundation

public enum SightloomError: LocalizedError, Sendable, Equatable {
    case missingImageInput
    case conflictingImageInput
    case invalidBase64
    case unreadableFile(String)
    case unsupportedFormat(String)
    case fileTooLarge(limitBytes: Int)
    case pathNotAllowed(String)
    case imageDecodeFailed(String)
    case pdfDecodeFailed(String)
    case missingQuestion
    case tooManyImages(maximum: Int)
    case modelUnavailable(String)
    case visionCapabilityUnavailable
    case generationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingImageInput:
            "Provide exactly one image input: a local file path in `path` or image bytes in `base64`."
        case .conflictingImageInput:
            "Provide either `path` or `base64`, not both."
        case .invalidBase64:
            "The `base64` value is not valid base64 image data. Paste raw base64 or a complete data URL."
        case .unreadableFile(let path):
            "Cannot read `\(path)`. Check that the file exists, is a regular file, and is readable."
        case .unsupportedFormat(let format):
            "Unsupported image format `\(format)`. Supported formats: PNG, JPEG, HEIC, WebP, GIF, TIFF, and PDF."
        case .fileTooLarge(let limit):
            "The image input exceeds the configured \(limit)-byte input limit. Downscale or export a smaller image."
        case .pathNotAllowed(let path):
            "Access to `\(path)` is blocked by Sightloom path allow-listing. Add its parent directory to `allowedRoots` in the Sightloom configuration if this image is intentional."
        case .imageDecodeFailed(let detail):
            "The image could not be decoded: \(detail)"
        case .pdfDecodeFailed(let detail):
            "The PDF could not be rendered: \(detail)"
        case .missingQuestion:
            "The `question` argument is required and must not be empty."
        case .tooManyImages(let maximum):
            "Too many images in one batch. Sightloom accepts at most \(maximum) images per batch."
        case .modelUnavailable(let reason):
            "Apple Intelligence on-device models are unavailable: \(reason). Enable Apple Intelligence in System Settings → Apple Intelligence, wait for model download to finish, then retry. OCR-only extraction still works through `extract_text`."
        case .visionCapabilityUnavailable:
            "This system model does not report the vision capability required for image understanding. Upgrade to macOS 27 or newer on Apple Silicon with Apple Intelligence enabled."
        case .generationFailed(let detail):
            "On-device description generation failed: \(detail)"
        }
    }
}
