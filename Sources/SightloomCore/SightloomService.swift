import CoreGraphics
import Foundation

public struct SightloomService: Sendable {
    public static let version = "0.1.0"

    let configuration: SightloomConfiguration
    let loader: ImageLoader
    let perceptionExtractor: PerceptionExtractor
    let languageAnalyzer: LanguageAnalyzer
    let cache: ResultCache?

    public init(configuration: SightloomConfiguration = .default) {
        self.configuration = configuration
        self.loader = ImageLoader(configuration: configuration)
        self.perceptionExtractor = PerceptionExtractor(ocrLanguages: configuration.ocrLanguages)
        self.languageAnalyzer = LanguageAnalyzer(includeImageAttachments: configuration.includeImageAttachments)
        self.cache = configuration.cacheEnabled
            ? try? ResultCache(directory: configuration.resolvedCacheDirectory, maximumBytes: configuration.cacheMaximumBytes)
            : nil
    }

    public func prewarm() async {
        await languageAnalyzer.prewarm()
        if let image = WarmupImage.make() {
            _ = await perceptionExtractor.analyze(image: image)
        }
    }

    public func prewarmAndWait() async {
        await languageAnalyzer.prewarmAndWait()
    }

    public func availability() async -> AvailabilityReport {
        await languageAnalyzer.availabilityReport(serverVersion: Self.version)
    }

    public func clearCache() async throws {
        guard let cache else { return }
        try await cache.clear()
    }

    public func extractText(
        _ input: ImageInput,
        languages: [String]? = nil
    ) async throws -> SightloomToolResult {
        let started = Date()
        let loaded = try loader.load(input)
        let effectiveLanguages = languages ?? configuration.ocrLanguages
        let key = cacheKey(loaded, tool: "extract_text", parameters: ["languages": effectiveLanguages.joined(separator: ",")])
        if let cached = await cachedMarkdown(for: key) {
            return result(markdown: cached, cached: true, started: started, pageCount: loaded.pages.count, modelUsed: false)
        }

        let perceptionStarted = Date()
        var pageTexts: [(pageNumber: Int, blocks: [TextBlock])] = []
        for page in loaded.pages {
            let blocks = try await perceptionExtractor.extractTextBlocks(image: page.cgImage, languages: effectiveLanguages)
            pageTexts.append((page.pageNumber, blocks))
        }
        let perceptionMilliseconds = milliseconds(since: perceptionStarted)
        let markdown = MarkdownRenderer.ocrText(
            pageTexts: pageTexts,
            loaded: loaded,
            cap: configuration.outputCharacterCap
        )
        await storeMarkdown(markdown, for: key)
        return result(markdown: markdown, cached: false, started: started, pageCount: loaded.pages.count, modelUsed: false, perceptionMilliseconds: perceptionMilliseconds)
    }

    public func describeImage(
        _ input: ImageInput,
        detail requestedDetail: DetailLevel? = nil,
        focus: String? = nil
    ) async throws -> SightloomToolResult {
        let detail = requestedDetail ?? configuration.defaultDetail
        let started = Date()
        let loaded = try loader.load(input)
        let key = cacheKey(loaded, tool: "describe_image", parameters: ["detail": detail.rawValue, "focus": focus ?? "", "attachments": configuration.includeImageAttachments ? "1" : "0"])
        if let cached = await cachedMarkdown(for: key) {
            return result(markdown: cached, cached: true, started: started, pageCount: loaded.pages.count, modelUsed: true)
        }

        let perceptionStarted = Date()
        let pages = await analyze(loaded)
        let perceptionMilliseconds = milliseconds(since: perceptionStarted)
        let warnings: [String]
        let modelUsed: Bool
        let markdown: String
        var languageMilliseconds: Int? = nil
        var languageUsage: LanguageUsageMetrics?
        do {
            let languageStarted = Date()
            let generationResult = try await languageAnalyzer.describeImage(pages: pages, detail: detail, focus: focus)
            let generation = generationResult.generation
            languageUsage = generationResult.usage
            languageMilliseconds = milliseconds(since: languageStarted)
            markdown = MarkdownRenderer.imageDescription(
                generation,
                pages: pages,
                loaded: loaded,
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = []
            modelUsed = true
        } catch SightloomError.modelUnavailable(let reason) where configuration.ocrFallbackWhenModelUnavailable {
            markdown = MarkdownRenderer.perceptionFallback(
                pages: pages,
                loaded: loaded,
                reason: reason,
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = ["Apple Intelligence unavailable; returned OCR-only fallback."]
            modelUsed = false
        } catch SightloomError.visionCapabilityUnavailable where configuration.ocrFallbackWhenModelUnavailable {
            markdown = MarkdownRenderer.perceptionFallback(
                pages: pages,
                loaded: loaded,
                reason: "missingVisionCapability",
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = ["System model lacks vision capability; returned OCR-only fallback."]
            modelUsed = false
        }
        await storeMarkdown(markdown, for: key)
        return result(markdown: markdown, cached: false, started: started, pageCount: loaded.pages.count, modelUsed: modelUsed, warnings: warnings, perceptionMilliseconds: perceptionMilliseconds, languageMilliseconds: languageMilliseconds, languageUsage: languageUsage)
    }

    public func describeUI(
        _ input: ImageInput,
        detail requestedDetail: DetailLevel? = nil,
        focus: String? = nil
    ) async throws -> SightloomToolResult {
        let detail = requestedDetail ?? configuration.defaultDetail
        let started = Date()
        let loaded = try loader.load(input)
        let key = cacheKey(loaded, tool: "describe_ui", parameters: ["detail": detail.rawValue, "focus": focus ?? "", "attachments": configuration.includeImageAttachments ? "1" : "0"])
        if let cached = await cachedMarkdown(for: key) {
            return result(markdown: cached, cached: true, started: started, pageCount: loaded.pages.count, modelUsed: true)
        }

        let perceptionStarted = Date()
        let pages = await analyze(loaded)
        let perceptionMilliseconds = milliseconds(since: perceptionStarted)
        let warnings: [String]
        let modelUsed: Bool
        let markdown: String
        var languageMilliseconds: Int? = nil
        var languageUsage: LanguageUsageMetrics?
        do {
            let languageStarted = Date()
            let generationResult = try await languageAnalyzer.describeUI(pages: pages, detail: detail, focus: focus)
            let generation = generationResult.generation
            languageUsage = generationResult.usage
            languageMilliseconds = milliseconds(since: languageStarted)
            markdown = MarkdownRenderer.uiDescription(
                generation,
                pages: pages,
                loaded: loaded,
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = []
            modelUsed = true
        } catch SightloomError.modelUnavailable(let reason) where configuration.ocrFallbackWhenModelUnavailable {
            markdown = MarkdownRenderer.perceptionFallback(
                pages: pages,
                loaded: loaded,
                reason: reason,
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = ["Apple Intelligence unavailable; returned OCR-only fallback."]
            modelUsed = false
        } catch SightloomError.visionCapabilityUnavailable where configuration.ocrFallbackWhenModelUnavailable {
            markdown = MarkdownRenderer.perceptionFallback(
                pages: pages,
                loaded: loaded,
                reason: "missingVisionCapability",
                detail: detail,
                cap: configuration.outputCharacterCap
            )
            warnings = ["System model lacks vision capability; returned OCR-only fallback."]
            modelUsed = false
        }
        await storeMarkdown(markdown, for: key)
        return result(markdown: markdown, cached: false, started: started, pageCount: loaded.pages.count, modelUsed: modelUsed, warnings: warnings, perceptionMilliseconds: perceptionMilliseconds, languageMilliseconds: languageMilliseconds, languageUsage: languageUsage)
    }

    public func askAboutImage(
        _ input: ImageInput,
        question: String,
        detail requestedDetail: DetailLevel? = nil
    ) async throws -> SightloomToolResult {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuestion.isEmpty else { throw SightloomError.missingQuestion }
        let detail = requestedDetail ?? configuration.defaultDetail
        let started = Date()
        let loaded = try loader.load(input)
        let key = cacheKey(loaded, tool: "ask_about_image", parameters: ["detail": detail.rawValue, "question": trimmedQuestion, "attachments": configuration.includeImageAttachments ? "1" : "0"])
        if let cached = await cachedMarkdown(for: key) {
            return result(markdown: cached, cached: true, started: started, pageCount: loaded.pages.count, modelUsed: true)
        }

        let perceptionStarted = Date()
        let pages = await analyze(loaded)
        let perceptionMilliseconds = milliseconds(since: perceptionStarted)
        let languageStarted = Date()
        let generationResult = try await languageAnalyzer.answerQuestion(question: trimmedQuestion, pages: pages, detail: detail)
        let generation = generationResult.generation
        let languageUsage = generationResult.usage
        let languageMilliseconds = milliseconds(since: languageStarted)
        let markdown = MarkdownRenderer.answer(
            generation,
            question: trimmedQuestion,
            pages: pages,
            cap: configuration.outputCharacterCap
        )
        await storeMarkdown(markdown, for: key)
        return result(markdown: markdown, cached: false, started: started, pageCount: loaded.pages.count, modelUsed: true, perceptionMilliseconds: perceptionMilliseconds, languageMilliseconds: languageMilliseconds, languageUsage: languageUsage)
    }

    func analyze(_ loaded: LoadedImage) async -> [AnalyzedPage] {
        await withTaskGroup(of: AnalyzedPage.self) { group in
            for page in loaded.pages {
                group.addTask {
                    let report = await self.perceptionExtractor.analyze(image: page.cgImage)
                    return AnalyzedPage(page: page, perception: report)
                }
            }
            var pages: [AnalyzedPage] = []
            for await page in group {
                pages.append(page)
            }
            return pages.sorted { $0.page.pageNumber < $1.page.pageNumber }
        }
    }

    func cacheKey(_ loaded: LoadedImage, tool: String, parameters: [String: String]) -> String {
        ResultCache.makeKey(imageHash: loaded.contentSHA256, tool: tool, parameters: parameters)
    }

    func cachedMarkdown(for key: String) async -> String? {
        guard let cache else { return nil }
        return await cache.markdown(for: key)
    }

    func storeMarkdown(_ markdown: String, for key: String) async {
        guard let cache else { return }
        await cache.store(markdown, for: key)
    }

    func result(
        markdown: String,
        cached: Bool,
        started: Date,
        pageCount: Int,
        modelUsed: Bool,
        warnings: [String] = [],
        perceptionMilliseconds: Int? = nil,
        languageMilliseconds: Int? = nil,
        languageUsage: LanguageUsageMetrics? = nil
    ) -> SightloomToolResult {
        SightloomToolResult(
            markdown: markdown,
            cached: cached,
            durationMilliseconds: Int((Date().timeIntervalSince(started) * 1_000).rounded()),
            pageCount: pageCount,
            modelUsed: modelUsed,
            warnings: warnings,
            perceptionMilliseconds: perceptionMilliseconds,
            languageMilliseconds: languageMilliseconds,
            languageUsage: languageUsage
        )
    }

    func milliseconds(since start: Date) -> Int {
        Int((Date().timeIntervalSince(start) * 1_000).rounded())
    }
}
