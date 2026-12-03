import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SightloomCore

@Test func base64AndDataURLDecodeToSameHashAsPath() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 1, green: 0, blue: 0), as: .png)
    let url = try TestSupport.write(png, named: "red.png", in: directory)
    let loader = ImageLoader(configuration: .default)

    let fromPath = try loader.load(.path(url.path))
    let fromBase64 = try loader.load(.base64(png.base64EncodedString()))
    let fromDataURL = try loader.load(.base64(TestSupport.dataURL(for: png)))

    #expect(fromBase64.contentSHA256 == fromPath.contentSHA256)
    #expect(fromDataURL.contentSHA256 == fromPath.contentSHA256)
    #expect(fromDataURL.formatIdentifier == "public.png")
    #expect(fromDataURL.sourceDescription == "base64 input")
}

@Test func invalidBase64Throws() {
    let loader = ImageLoader(configuration: .default)
    #expect(TestSupport.sightloomError { try loader.load(.base64("a")) } == .invalidBase64)
}

@Test func emptyFileAndEmptyBase64ThrowDecodeFailure() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let emptyFile = try TestSupport.write(Data(), named: "empty.png", in: directory)
    let loader = ImageLoader(configuration: .default)

    #expect(TestSupport.sightloomError { try loader.load(.path(emptyFile.path)) } == .imageDecodeFailed("empty input"))
    #expect(TestSupport.sightloomError { try loader.load(.base64("")) } == .imageDecodeFailed("empty input"))
}

@Test func fileExceedingMaximumInputBytesThrows() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 0, green: 1, blue: 0), as: .png)
    let url = try TestSupport.write(png, named: "large.png", in: directory)
    let loader = ImageLoader(configuration: SightloomConfiguration(maximumInputBytes: 64))

    #expect(TestSupport.sightloomError { try loader.load(.path(url.path)) } == .fileTooLarge(limitBytes: 64))
}

@Test func corruptBytesThrowDecodeOrFormatError() throws {
    let loader = ImageLoader(configuration: .default)
    let garbage = Data("this is definitely not an image".utf8).base64EncodedString()
    let error = TestSupport.sightloomError { try loader.load(.base64(garbage)) }
    let isExpectedFailure: Bool
    switch error {
    case .imageDecodeFailed?, .unsupportedFormat?: isExpectedFailure = true
    default: isExpectedFailure = false
    }
    #expect(isExpectedFailure)
}

@Test func missingFileAndDirectoryPathThrowUnreadable() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let loader = ImageLoader(configuration: SightloomConfiguration(allowedRoots: [directory.path]))

    let missing = directory.appendingPathComponent("missing.png").path
    #expect(TestSupport.sightloomError { try loader.load(.path(missing)) } == .unreadableFile(missing))
    #expect(TestSupport.sightloomError { try loader.load(.path(directory.path)) } == .unreadableFile(directory.path))
}

@Test func pathOutsideAllowedRootsIsRejected() throws {
    let allowed = try TestSupport.makeTemporaryDirectory()
    let outside = try TestSupport.makeTemporaryDirectory()
    defer {
        try? FileManager.default.removeItem(at: allowed)
        try? FileManager.default.removeItem(at: outside)
    }
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 0, green: 0, blue: 1), as: .png)
    let url = try TestSupport.write(png, named: "outside.png", in: outside)
    let loader = ImageLoader(configuration: SightloomConfiguration(allowedRoots: [allowed.path]))

    #expect(TestSupport.sightloomError { try loader.load(.path(url.path)) } == .pathNotAllowed(url.path))
}

@Test func pathInsideAllowedRootsLoads() throws {
    let allowed = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: allowed) }
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 0, green: 0, blue: 1), as: .png)
    let url = try TestSupport.write(png, named: "inside.png", in: allowed)
    let loader = ImageLoader(configuration: SightloomConfiguration(allowedRoots: [allowed.path]))

    let loaded = try loader.load(.path(url.path))
    #expect(loaded.pages.count == 1)
}

@Test func sensitivePathsAreRejectedEvenInsideAllowedRoots() throws {
    let root = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: root) }
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 1, green: 1, blue: 0), as: .png)
    let loader = ImageLoader(configuration: SightloomConfiguration(allowedRoots: [root.path]))

    for component in [".ssh", ".aws", ".gnupg", ".kube", "Library/Keychains"] {
        let directory = root.appendingPathComponent(component, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = try TestSupport.write(png, named: "secret.png", in: directory)
        #expect(TestSupport.sightloomError { try loader.load(.path(url.path)) } == .pathNotAllowed(url.path), "\(component) should be blocked")
    }
}

@Test func supportedFormatsDecodeWithExpectedIdentifiers() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let image = try TestSupport.solidImage(red: 0.2, green: 0.4, blue: 0.8)
    let loader = ImageLoader(configuration: .default)
    let expectations: [(UTType, String)] = [
        (.png, "public.png"),
        (.jpeg, "public.jpeg"),
        (.tiff, "public.tiff"),
        (.gif, "com.compuserve.gif")
    ]
    for (type, identifier) in expectations {
        let data = try TestSupport.encode(image, as: type)
        let url = try TestSupport.write(data, named: "format.\(type.preferredFilenameExtension ?? "img")", in: directory)
        let loaded = try loader.load(.path(url.path))
        #expect(loaded.formatIdentifier == identifier, "\(type.identifier) decoded as \(loaded.formatIdentifier)")
        #expect(loaded.pages.first?.cgImage.width == 32)
    }
}

@Test func largeImagesAreDownscaledForAnalysis() throws {
    let png = try TestSupport.encode(try TestSupport.solidImage(red: 0.5, green: 0.5, blue: 0.5, width: 256, height: 128), as: .png)
    let loader = ImageLoader(configuration: SightloomConfiguration(maximumImageDimension: 64))

    let loaded = try loader.load(.base64(png.base64EncodedString()))
    let page = try #require(loaded.pages.first)
    #expect(loaded.downscaled == true)
    #expect(loaded.originalPixelWidth == 256)
    #expect(loaded.originalPixelHeight == 128)
    #expect(page.cgImage.width <= 64 && page.cgImage.height <= 64)
}

@Test func generatedPDFRendersLimitedPages() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let pdf = try TestSupport.makePDFData(pageTexts: ["Page One", "Page Two", "Page Three", "Page Four"])
    let url = try TestSupport.write(pdf, named: "four-pages.pdf", in: directory)
    let loader = ImageLoader(configuration: SightloomConfiguration(pdfPageLimit: 2))

    let loaded = try loader.load(.path(url.path))
    #expect(loaded.formatIdentifier == "com.adobe.pdf")
    #expect(loaded.pages.count == 2)
    #expect(loaded.pages.map(\.pageNumber) == [1, 2])
}

@Test func corruptPDFThrowsPDFDecodeFailure() {
    let loader = ImageLoader(configuration: .default)
    let corrupt = Data("%PDF-1.4\nnot-valid-pdf".utf8).base64EncodedString()
    let error = TestSupport.sightloomError { try loader.load(.base64(corrupt)) }
    guard case .pdfDecodeFailed? = error else {
        Issue.record("Expected pdfDecodeFailed, got \(String(describing: error))")
        return
    }
}
