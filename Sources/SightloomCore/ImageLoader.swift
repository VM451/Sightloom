import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public struct ImageLoader: Sendable {
    public var configuration: SightloomConfiguration

    public init(configuration: SightloomConfiguration) {
        self.configuration = configuration
    }

    public func load(_ input: ImageInput) throws -> LoadedImage {
        switch input {
        case .path(let path):
            let url = try validatedFileURL(for: path)
            let data: Data
            do {
                data = try Data(contentsOf: url, options: [.mappedIfSafe])
            } catch {
                throw SightloomError.unreadableFile(url.path)
            }
            return try decode(data: data, sourceDescription: url.path)
        case .base64(let encoded):
            let payload: String
            if let comma = encoded.firstIndex(of: ","), encoded[..<comma].contains("base64") {
                payload = String(encoded[encoded.index(after: comma)...])
            } else {
                payload = encoded
            }
            guard let data = Data(base64Encoded: payload, options: [.ignoreUnknownCharacters]) else {
                throw SightloomError.invalidBase64
            }
            return try decode(data: data, sourceDescription: "base64 input")
        }
    }

    private func validatedFileURL(for rawPath: String) throws -> URL {
        let expanded = (rawPath as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded).standardizedFileURL.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SightloomError.unreadableFile(url.path)
        }
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        guard !isDirectory.boolValue else {
            throw SightloomError.unreadableFile(url.path)
        }
        guard isAllowed(url) else {
            throw SightloomError.pathNotAllowed(url.path)
        }
        return url
    }

    private func isAllowed(_ url: URL) -> Bool {
        let sensitiveFragments = [
            "/.ssh/", "/.gnupg/", "/.aws/", "/.azure/", "/.kube/", "/Library/Keychains/"
        ]
        let path = url.path
        if sensitiveFragments.contains(where: { path.contains($0) }) {
            return false
        }
        return configuration.resolvedAllowedRoots.contains { root in
            path == root.path || path.hasPrefix(root.path.hasSuffix("/") ? root.path : root.path + "/")
        }
    }

    private func decode(data: Data, sourceDescription: String) throws -> LoadedImage {
        guard !data.isEmpty else { throw SightloomError.imageDecodeFailed("empty input") }
        guard data.count <= configuration.maximumInputBytes else {
            throw SightloomError.fileTooLarge(limitBytes: configuration.maximumInputBytes)
        }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
            let pages = try renderPDF(data: data)
            return LoadedImage(
                pages: pages,
                contentSHA256: hash,
                byteCount: data.count,
                formatIdentifier: "com.adobe.pdf",
                sourceDescription: sourceDescription,
                downscaled: false,
                originalPixelWidth: pages.first?.cgImage.width,
                originalPixelHeight: pages.first?.cgImage.height
            )
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw SightloomError.imageDecodeFailed("ImageIO could not read the data")
        }
        let typeIdentifier = CGImageSourceGetType(source) as String? ?? "unknown"
        guard Self.supportedImageTypes.contains(typeIdentifier) else {
            throw SightloomError.unsupportedFormat(typeIdentifier)
        }

        var originalWidth: Int?
        var originalHeight: Int?
        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            originalWidth = properties[kCGImagePropertyPixelWidth] as? Int
            originalHeight = properties[kCGImagePropertyPixelHeight] as? Int
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: configuration.maximumImageDimension
        ]
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
        guard let image else {
            throw SightloomError.imageDecodeFailed("no decodable first frame")
        }
        let downscaled = image.width < (originalWidth ?? image.width) || image.height < (originalHeight ?? image.height)
        return LoadedImage(
            pages: [ImagePage(cgImage: image, pageNumber: 1)],
            contentSHA256: hash,
            byteCount: data.count,
            formatIdentifier: typeIdentifier,
            sourceDescription: sourceDescription,
            downscaled: downscaled,
            originalPixelWidth: originalWidth,
            originalPixelHeight: originalHeight
        )
    }

    private func renderPDF(data: Data) throws -> [ImagePage] {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw SightloomError.pdfDecodeFailed("PDFKit could not open the document")
        }
        let pageCount = min(document.pageCount, configuration.pdfPageLimit)
        var rendered: [ImagePage] = []
        rendered.reserveCapacity(pageCount)
        for index in 0..<pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let longestSide = max(bounds.width, bounds.height)
            let scale = min(2.0, CGFloat(configuration.maximumImageDimension) / max(longestSide, 1))
            let width = max(1, Int((bounds.width * scale).rounded()))
            let height = max(1, Int((bounds.height * scale).rounded()))
            guard let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: context)
            if let image = context.makeImage() {
                rendered.append(ImagePage(cgImage: image, pageNumber: index + 1))
            }
        }
        guard !rendered.isEmpty else {
            throw SightloomError.pdfDecodeFailed("no pages could be rendered")
        }
        return rendered
    }

    private static let supportedImageTypes: Set<String> = [
        "public.png",
        "public.jpeg",
        "public.heic",
        "public.heif",
        "org.webmproject.webp",
        "com.compuserve.gif",
        "public.tiff"
    ]
}
