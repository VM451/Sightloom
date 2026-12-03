import CoreGraphics
import Foundation

public enum ImageInput: Sendable, Equatable {
    case path(String)
    case base64(String)

    public init(path: String?, base64: String?) throws {
        let cleanPath = path?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBase64 = base64?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasPath = cleanPath?.isEmpty == false
        let hasBase64 = cleanBase64?.isEmpty == false
        switch (hasPath, hasBase64) {
        case (true, false): self = .path(cleanPath!)
        case (false, true): self = .base64(cleanBase64!)
        case (false, false): throw SightloomError.missingImageInput
        case (true, true): throw SightloomError.conflictingImageInput
        }
    }
}

public struct ImagePage: @unchecked Sendable {
    public var cgImage: CGImage
    public var pageNumber: Int

    public init(cgImage: CGImage, pageNumber: Int) {
        self.cgImage = cgImage
        self.pageNumber = pageNumber
    }
}

public struct LoadedImage: @unchecked Sendable {
    public var pages: [ImagePage]
    public var contentSHA256: String
    public var byteCount: Int
    public var formatIdentifier: String
    public var sourceDescription: String
    public var downscaled: Bool
    public var originalPixelWidth: Int?
    public var originalPixelHeight: Int?

    public init(
        pages: [ImagePage],
        contentSHA256: String,
        byteCount: Int,
        formatIdentifier: String,
        sourceDescription: String,
        downscaled: Bool,
        originalPixelWidth: Int?,
        originalPixelHeight: Int?
    ) {
        self.pages = pages
        self.contentSHA256 = contentSHA256
        self.byteCount = byteCount
        self.formatIdentifier = formatIdentifier
        self.sourceDescription = sourceDescription
        self.downscaled = downscaled
        self.originalPixelWidth = originalPixelWidth
        self.originalPixelHeight = originalPixelHeight
    }
}
