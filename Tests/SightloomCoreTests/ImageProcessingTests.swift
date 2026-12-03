import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import SightloomCore

@Test func dominantColorsUseFullEightBitChannelRange() throws {
    let white = try makeSolidImage(red: 1, green: 1, blue: 1)
    let whiteColors = DominantColorExtractor.extract(from: white)
    #expect(whiteColors.first?.hex == "#FFFFFF")
    #expect(whiteColors.first?.approximateName == "white")

    let blue = try makeSolidImage(red: 0, green: 0, blue: 1)
    let blueColors = DominantColorExtractor.extract(from: blue)
    #expect(blueColors.first?.hex == "#0000FF")
    #expect(blueColors.first?.approximateName == "blue")
}

@Test func imageLoaderDecodesPNGAndComputesStableHash() throws {
    let url = try writeSolidPNG(red: 1, green: 1, blue: 1)
    defer { try? FileManager.default.removeItem(at: url) }
    let loader = ImageLoader(configuration: .default)
    let loaded = try loader.load(.path(url.path))
    #expect(loaded.pages.count == 1)
    #expect(loaded.formatIdentifier == "public.png")
    #expect(loaded.contentSHA256.count == 64)
    #expect(loaded.pages.first?.cgImage.width == 32)
    #expect(loaded.pages.first?.cgImage.height == 32)
}

@Test func extractorFindsFixtureTextWithExplicitLanguage() async throws {
    let image = try fixtureCGImage()
    let extractor = PerceptionExtractor(ocrLanguages: ["en-US"])
    let blocks = try await extractor.extractTextBlocks(image: image)
    let text = blocks.map(\.text).joined(separator: "\n")
    #expect(text.contains("Settings"))
    #expect(text.contains("Allow Notifications"))
    #expect(blocks.map(\.readingOrder) == Array(1...blocks.count))
}

@Test func compactSummaryContainsTextPositionsAndColors() async throws {
    let image = try fixtureCGImage()
    let extractor = PerceptionExtractor(ocrLanguages: ["en-US"])
    let report = await extractor.analyze(image: image)
    let summary = report.compactSummary(maximumTextBlocks: 10)
    #expect(summary.contains("OCR text"))
    #expect(summary.contains("[top-left] Settings"))
    #expect(summary.contains("Dominant colors"))
}

private func fixtureCGImage() throws -> CGImage {
    let testsDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let url = testsDirectory.appendingPathComponent("Fixtures/ui-settings.png")
    let data = try Data(contentsOf: url)
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw SightloomError.imageDecodeFailed("test fixture could not be decoded")
    }
    return image
}

private func writeSolidPNG(red: CGFloat, green: CGFloat, blue: CGFloat) throws -> URL {
    let image = try makeSolidImage(red: red, green: green, blue: blue)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("sightloom-test-\(UUID().uuidString).png")
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw SightloomError.imageDecodeFailed("could not create test PNG destination")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw SightloomError.imageDecodeFailed("could not write test PNG")
    }
    return url
}

private func makeSolidImage(red: CGFloat, green: CGFloat, blue: CGFloat) throws -> CGImage {
    guard let context = CGContext(
        data: nil,
        width: 32,
        height: 32,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw SightloomError.imageDecodeFailed("could not create test context")
    }
    context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
    guard let image = context.makeImage() else {
        throw SightloomError.imageDecodeFailed("could not render test image")
    }
    return image
}
