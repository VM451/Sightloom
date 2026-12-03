import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import SightloomCore

enum TestSupport {
    enum Failure: Error {
        case rendering(String)
    }

    static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    static func fixtureURL(_ name: String) -> URL {
        repositoryRoot.appendingPathComponent("Tests/Fixtures", isDirectory: true).appendingPathComponent(name)
    }

    static func benchmarkURL(_ relativePath: String) -> URL {
        repositoryRoot.appendingPathComponent("Benchmarks/Corpus", isDirectory: true).appendingPathComponent(relativePath)
    }

    static func makeTemporaryDirectory() throws -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("sightloom-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.resolvingSymlinksInPath()
    }

    static func makeImage(width: Int, height: Int, draw: (CGContext) -> Void) throws -> CGImage {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw Failure.rendering("could not create bitmap context")
        }
        draw(context)
        guard let image = context.makeImage() else {
            throw Failure.rendering("could not create image")
        }
        return image
    }

    static func solidImage(red: CGFloat, green: CGFloat, blue: CGFloat, width: Int = 32, height: Int = 32) throws -> CGImage {
        try makeImage(width: width, height: height) { context in
            context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    static func encode(_ image: CGImage, as type: UTType) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else {
            throw Failure.rendering("could not create image destination for \(type.identifier)")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw Failure.rendering("could not finalize \(type.identifier)")
        }
        return output as Data
    }

    static func makePDFData(pageTexts: [String]) throws -> Data {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("generated.pdf")
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
            throw Failure.rendering("could not create PDF context")
        }
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 48, nil)
        for text in pageTexts {
            context.beginPDFPage(nil)
            let attributed = NSAttributedString(string: text, attributes: [.font: font])
            let line = CTLineCreateWithAttributedString(attributed)
            context.textPosition = CGPoint(x: 60, y: 600)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return try Data(contentsOf: url)
    }

    static func write(_ data: Data, named name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    static func dataURL(for data: Data, mimeType: String = "image/png") -> String {
        "data:\(mimeType);base64,\(data.base64EncodedString())"
    }

    static func sightloomError<T>(_ body: () throws -> T) -> SightloomError? {
        do {
            _ = try body()
            return nil
        } catch let error as SightloomError {
            return error
        } catch {
            return nil
        }
    }
}
