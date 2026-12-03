import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import SightloomCore

@Test func inlineConfigJSONOverridesConfigFile() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("config.json")
    try Data(#"{"outputCharacterCap":222}"#.utf8).write(to: file)

    let configuration = try SightloomConfiguration.load(environment: [
        "SIGHTLOOM_CONFIG_JSON": #"{"outputCharacterCap":111}"#,
        "SIGHTLOOM_CONFIG": file.path
    ])
    #expect(configuration.outputCharacterCap == 111)
}

@Test func explicitConfigFileOverridesPluginDataConfig() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let pluginData = directory.appendingPathComponent("plugin-data", isDirectory: true)
    try FileManager.default.createDirectory(at: pluginData, withIntermediateDirectories: true)
    try Data(#"{"outputCharacterCap":333}"#.utf8).write(to: pluginData.appendingPathComponent("config.json"))
    let file = directory.appendingPathComponent("explicit.json")
    try Data(#"{"outputCharacterCap":222}"#.utf8).write(to: file)

    let configuration = try SightloomConfiguration.load(environment: [
        "SIGHTLOOM_CONFIG": file.path,
        "PLUGIN_DATA": pluginData.path
    ])
    #expect(configuration.outputCharacterCap == 222)
}

@Test func pluginDataConfigLoadsWhenExplicitVariablesAbsent() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try Data(#"{"outputCharacterCap":333,"batchImageLimit":3}"#.utf8).write(to: directory.appendingPathComponent("config.json"))

    let configuration = try SightloomConfiguration.load(environment: ["PLUGIN_DATA": directory.path])
    #expect(configuration.outputCharacterCap == 333)
    #expect(configuration.batchImageLimit == 3)
}

@Test func invalidInlineConfigJSONThrows() {
    #expect(throws: DecodingError.self) {
        _ = try SightloomConfiguration.load(environment: ["SIGHTLOOM_CONFIG_JSON": "{ not json"])
    }
}

@Test func missingConfigFallsBackToDefaults() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let configuration = try SightloomConfiguration.load(environment: ["PLUGIN_DATA": directory.path])
    #expect(configuration == .default)
}

@Test func explicitCacheDirectoryIsUsedWithTildeExpansion() {
    let configuration = SightloomConfiguration(cacheDirectory: "~/sightloom-explicit-cache")
    #expect(configuration.resolvedCacheDirectory.path == (("~/sightloom-explicit-cache") as NSString).expandingTildeInPath)
    #expect(!configuration.resolvedCacheDirectory.path.contains("~"))
}

@Test func explicitAllowedRootsAreUsedWhenProvided() throws {
    let directory = try TestSupport.makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let configuration = SightloomConfiguration(allowedRoots: [directory.path])
    #expect(configuration.resolvedAllowedRoots.map(\.path) == [directory.path])
}

@Test func emptyAllowedRootsFallBackToDefaultRoots() {
    let roots = SightloomConfiguration(allowedRoots: []).resolvedAllowedRoots
    #expect(roots.count >= 4)
    #expect(roots.contains { $0.path == "/tmp" || $0.path == "/private/tmp" })
}

@Test func everySightloomErrorHasDescription() {
    let errors: [SightloomError] = [
        .missingImageInput,
        .conflictingImageInput,
        .invalidBase64,
        .unreadableFile("/tmp/missing.png"),
        .unsupportedFormat("public.svg-image"),
        .fileTooLarge(limitBytes: 1_024),
        .pathNotAllowed("/etc/hosts"),
        .imageDecodeFailed("corrupt"),
        .pdfDecodeFailed("corrupt"),
        .missingQuestion,
        .tooManyImages(maximum: 8),
        .modelUnavailable("notEnabled"),
        .visionCapabilityUnavailable,
        .generationFailed("timeout")
    ]
    #expect(errors.count == 14)
    for error in errors {
        #expect(error.errorDescription?.isEmpty == false, "\(error) has no description")
    }
}

@Test func dominantColorsReportSolidColors() throws {
    let cases: [(red: CGFloat, green: CGFloat, blue: CGFloat, hex: String, name: String)] = [
        (0, 0, 0, "#000000", "black"),
        (1, 0, 0, "#FF0000", "red"),
        (0, 1, 0, "#00FF00", "green"),
        (1, 1, 0, "#FFFF00", "yellow"),
        (0.5, 0.5, 0.5, "#838383", "gray")
    ]
    for expected in cases {
        let image = try TestSupport.solidImage(red: expected.red, green: expected.green, blue: expected.blue)
        let colors = DominantColorExtractor.extract(from: image)
        #expect(colors.first?.hex == expected.hex, "expected \(expected.hex)")
        #expect(colors.first?.approximateName == expected.name)
        #expect((colors.first?.proportion ?? 0) > 0.99)
    }
}

@Test func dominantColorsSplitEvenlyForTwoColorImage() throws {
    let image = try TestSupport.makeImage(width: 64, height: 64) { context in
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: 32, y: 0, width: 32, height: 64))
    }
    let colors = DominantColorExtractor.extract(from: image)
    let top = Array(colors.prefix(2))
    #expect(Set(top.map(\.hex)) == ["#FF0000", "#0000FF"])
    for fact in top {
        #expect(abs(fact.proportion - 0.5) < 0.05, "\(fact.hex) proportion \(fact.proportion)")
    }
}

@Test func ocrExtractsGroundTruthTextAcrossBenchmarkCategories() async throws {
    let expectations: [(path: String, phrases: [String])] = [
        ("error-dialogs/error-dialog-00.png", ["Sync Failed", "Delete Files"]),
        ("diagrams/diagram-pipeline-00.png", ["Pipeline Architecture", "Collect", "Validate"]),
        ("mockups/mobile-mockup-00.png", ["Budgetly", "Start Trial"])
    ]
    let extractor = PerceptionExtractor(ocrLanguages: ["en-US"])
    for expectation in expectations {
        let image = try benchmarkImage(expectation.path)
        let text = try await extractor.extractTextBlocks(image: image).map(\.text).joined(separator: "\n")
        for phrase in expectation.phrases {
            #expect(text.localizedCaseInsensitiveContains(phrase), "\(expectation.path) OCR missing \"\(phrase)\" in:\n\(text)")
        }
    }
}

private func benchmarkImage(_ relativePath: String) throws -> CGImage {
    let url = TestSupport.benchmarkURL(relativePath)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw SightloomError.imageDecodeFailed("benchmark image \(relativePath) could not be decoded")
    }
    return image
}
