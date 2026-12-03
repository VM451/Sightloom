import Foundation
import Testing
@testable import SightloomCore

@Test func extractTextCacheLifecycleFollowsPathCallsAndClear() async throws {
    let fixtures = try ServiceFixture()
    defer { fixtures.cleanUp() }
    let service = fixtures.service()

    let first = try await service.extractText(.path(fixtures.uiSettingsPath), languages: ["en-US"])
    #expect(first.cached == false)
    #expect(first.perceptionMilliseconds != nil)
    #expect(first.markdown.contains("Settings"))

    let second = try await service.extractText(.path(fixtures.uiSettingsPath), languages: ["en-US"])
    #expect(second.cached == true)
    #expect(second.markdown == first.markdown)

    try await service.clearCache()
    let third = try await service.extractText(.path(fixtures.uiSettingsPath), languages: ["en-US"])
    #expect(third.cached == false)
}

@Test func base64AndDataURLExtractionHitsPathCacheEntry() async throws {
    let fixtures = try ServiceFixture()
    defer { fixtures.cleanUp() }
    let service = fixtures.service()
    let bytes = try Data(contentsOf: TestSupport.fixtureURL("ui-settings.png"))

    let fromPath = try await service.extractText(.path(fixtures.uiSettingsPath), languages: ["en-US"])
    let fromBase64 = try await service.extractText(.base64(bytes.base64EncodedString()), languages: ["en-US"])
    let fromDataURL = try await service.extractText(.base64(TestSupport.dataURL(for: bytes)), languages: ["en-US"])

    #expect(fromBase64.cached == true)
    #expect(fromDataURL.cached == true)
    #expect(fromBase64.markdown == fromPath.markdown)
    #expect(fromDataURL.markdown == fromPath.markdown)
    #expect(fromBase64.markdown.contains("Allow Notifications"))
}

@Test func extractTextOnTwoPagePDFReturnsTextFromBothPages() async throws {
    let fixtures = try ServiceFixture()
    defer { fixtures.cleanUp() }
    let service = fixtures.service()
    let pdf = try TestSupport.makePDFData(pageTexts: ["Alpha Report", "Bravo Summary"])

    let result = try await service.extractText(.base64(TestSupport.dataURL(for: pdf, mimeType: "application/pdf")), languages: ["en-US"])
    #expect(result.pageCount == 2)
    #expect(result.markdown.contains("## Page 1"))
    #expect(result.markdown.contains("## Page 2"))
    #expect(result.markdown.localizedCaseInsensitiveContains("Alpha"))
    #expect(result.markdown.localizedCaseInsensitiveContains("Bravo"))
}

@Test func askAboutImageRejectsEmptyOrWhitespaceQuestion() async throws {
    let fixtures = try ServiceFixture()
    defer { fixtures.cleanUp() }
    let service = fixtures.service()

    for question in ["", "   \n\t "] {
        let error = await thrownError { try await service.askAboutImage(.path(fixtures.uiSettingsPath), question: question) }
        #expect(error == .missingQuestion, "question \(question.debugDescription) should be rejected")
    }
}

@Test func describeImagesRejectsBatchesOverLimit() async throws {
    let fixtures = try ServiceFixture(batchImageLimit: 2)
    defer { fixtures.cleanUp() }
    let service = fixtures.service()
    let inputs = Array(repeating: ImageInput.path(fixtures.uiSettingsPath), count: 3)

    let error = await thrownError { try await service.describeImages(inputs) }
    #expect(error == .tooManyImages(maximum: 2))
}

@Test func includeImageAttachmentsIsolatesDescribeCacheEntries() async throws {
    let fixtures = try ServiceFixture()
    defer { fixtures.cleanUp() }
    let withAttachments = fixtures.service(includeImageAttachments: true)
    let withoutAttachments = fixtures.service(includeImageAttachments: false)
    let loaded = try ImageLoader(configuration: fixtures.configuration).load(.path(fixtures.uiSettingsPath))
    let cache = try ResultCache(directory: fixtures.cacheDirectory, maximumBytes: fixtures.configuration.cacheMaximumBytes)

    for tool in ["describe_image", "describe_ui"] {
        for (attachments, sentinel) in [("1", "cached with attachments"), ("0", "cached without attachments")] {
            let key = ResultCache.makeKey(
                imageHash: loaded.contentSHA256,
                tool: tool,
                parameters: ["detail": "standard", "focus": "", "attachments": attachments]
            )
            await cache.store(sentinel, for: key)
        }
    }

    let described = try await withAttachments.describeImage(.path(fixtures.uiSettingsPath))
    #expect(described.cached == true)
    #expect(described.markdown == "cached with attachments")

    let describedWithout = try await withoutAttachments.describeImage(.path(fixtures.uiSettingsPath))
    #expect(describedWithout.cached == true)
    #expect(describedWithout.markdown == "cached without attachments")

    let uiWith = try await withAttachments.describeUI(.path(fixtures.uiSettingsPath))
    #expect(uiWith.cached == true)
    #expect(uiWith.markdown == "cached with attachments")
}

private struct ServiceFixture {
    let directory: URL
    let cacheDirectory: URL
    let configuration: SightloomConfiguration
    let uiSettingsPath: String

    init(batchImageLimit: Int = 8) throws {
        directory = try TestSupport.makeTemporaryDirectory()
        cacheDirectory = directory.appendingPathComponent("cache", isDirectory: true)
        uiSettingsPath = TestSupport.fixtureURL("ui-settings.png").path
        configuration = SightloomConfiguration(
            ocrLanguages: ["en-US"],
            cacheEnabled: true,
            cacheDirectory: cacheDirectory.path,
            batchImageLimit: batchImageLimit,
            allowedRoots: [TestSupport.repositoryRoot.path, directory.path]
        )
    }

    func service(includeImageAttachments: Bool = true) -> SightloomService {
        var configuration = configuration
        configuration.includeImageAttachments = includeImageAttachments
        return SightloomService(configuration: configuration)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }
}

private func thrownError<T>(_ body: () async throws -> T) async -> SightloomError? {
    do {
        _ = try await body()
        return nil
    } catch let error as SightloomError {
        return error
    } catch {
        return nil
    }
}
