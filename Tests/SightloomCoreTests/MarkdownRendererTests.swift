import Foundation
import Testing
@testable import SightloomCore

private func analyzedPage(_ number: Int, texts: [String]) throws -> AnalyzedPage {
    let blocks = texts.enumerated().map { index, text in
        TextBlock(
            text: text,
            confidence: 0.98,
            bounds: NormalizedBounds(x: 0.1, y: 0.8, width: 0.3, height: 0.05),
            region: "top-left",
            readingOrder: index + 1,
            isTitle: false
        )
    }
    let perception = PerceptionReport(
        imageWidth: 32,
        imageHeight: 32,
        textBlocks: blocks,
        classifications: [],
        rectangles: [],
        barcodes: [],
        faceCount: 0,
        faceRegions: [],
        salientRegions: [],
        dominantColors: [ColorFact(hex: "#0000FF", proportion: 1, approximateName: "blue")],
        warnings: []
    )
    return AnalyzedPage(
        page: ImagePage(cgImage: try TestSupport.solidImage(red: 0, green: 0, blue: 1), pageNumber: number),
        perception: perception
    )
}

private func loadedImage(pageCount: Int = 1, downscaled: Bool = false) throws -> LoadedImage {
    let image = try TestSupport.solidImage(red: 0, green: 0, blue: 0)
    return LoadedImage(
        pages: (1...pageCount).map { ImagePage(cgImage: image, pageNumber: $0) },
        contentSHA256: "hash",
        byteCount: 1_024,
        formatIdentifier: "public.png",
        sourceDescription: "/tmp/sample.png",
        downscaled: downscaled,
        originalPixelWidth: downscaled ? 2_048 : 32,
        originalPixelHeight: downscaled ? 1_024 : 32
    )
}

@Test func imageDescriptionIncludesAllPopulatedSections() throws {
    let generation = ImageDescriptionGeneration(
        overview: "A settings window.",
        elements: ["Sidebar on the left"],
        visualDetails: ["Blue primary button"],
        caveats: ["Small text may be blurry"],
        confidence: "high"
    )
    let markdown = MarkdownRenderer.imageDescription(
        generation,
        pages: [try analyzedPage(1, texts: ["Settings"])],
        loaded: try loadedImage(),
        detail: .standard,
        cap: 10_000
    )
    #expect(markdown.contains("# Image description"))
    #expect(markdown.contains("## Overview\nA settings window."))
    #expect(markdown.contains("## Visible text\n- Settings"))
    #expect(markdown.contains("## Elements\n- Sidebar on the left"))
    #expect(markdown.contains("## Colors, layout, and style\n- Blue primary button"))
    #expect(markdown.contains("- Confidence: high"))
    #expect(markdown.contains("- Caveat: Small text may be blurry"))
    #expect(markdown.contains("## Metadata"))
    #expect(markdown.contains("- Detail: standard"))
}

@Test func imageDescriptionOmitsEmptyOptionalSections() throws {
    let generation = ImageDescriptionGeneration(
        overview: "A plain image.",
        elements: [],
        visualDetails: [],
        caveats: [],
        confidence: "low"
    )
    let markdown = MarkdownRenderer.imageDescription(
        generation,
        pages: [try analyzedPage(1, texts: [])],
        loaded: try loadedImage(),
        detail: .brief,
        cap: 10_000
    )
    #expect(!markdown.contains("## Elements"))
    #expect(!markdown.contains("## Colors, layout, and style"))
    #expect(markdown.contains("## Visible text\nNo text detected."))
    #expect(markdown.contains("## Confidence and caveats\n- Confidence: low"))
}

@Test func uiDescriptionIncludesAllPopulatedSections() throws {
    let generation = UIDescriptionGeneration(
        overview: "A dialog for syncing photos.",
        components: ["Title label at top"],
        layout: ["Buttons aligned trailing"],
        style: ["Red destructive button"],
        issues: ["Sync failed banner"],
        caveats: ["Font family unknown"],
        confidence: "medium"
    )
    let markdown = MarkdownRenderer.uiDescription(
        generation,
        pages: [try analyzedPage(1, texts: ["Sync Failed"])],
        loaded: try loadedImage(),
        detail: .detailed,
        cap: 10_000
    )
    #expect(markdown.contains("# UI description"))
    #expect(markdown.contains("## Component hierarchy\n- Title label at top"))
    #expect(markdown.contains("## Layout and spacing\n- Buttons aligned trailing"))
    #expect(markdown.contains("## Colors and style\n- Red destructive button"))
    #expect(markdown.contains("## Visible errors and states\n- Sync failed banner"))
    #expect(markdown.contains("- Caveat: Font family unknown"))
}

@Test func uiDescriptionOmitsEmptyOptionalSections() throws {
    let generation = UIDescriptionGeneration(
        overview: "A screen.",
        components: [],
        layout: [],
        style: [],
        issues: [],
        caveats: [],
        confidence: "high"
    )
    let markdown = MarkdownRenderer.uiDescription(
        generation,
        pages: [try analyzedPage(1, texts: [])],
        loaded: try loadedImage(),
        detail: .standard,
        cap: 10_000
    )
    #expect(!markdown.contains("## Component hierarchy"))
    #expect(!markdown.contains("## Layout and spacing"))
    #expect(!markdown.contains("## Colors and style"))
    #expect(!markdown.contains("## Visible errors and states"))
    #expect(markdown.contains("## Confidence and caveats"))
}

@Test func answerRendersEvidenceAndFallback() {
    let populated = ImageAnswerGeneration(
        answer: "The button is blue.",
        evidence: ["Save Changes button is blue"],
        confidence: "high",
        caveats: ["Color may vary with display profile"]
    )
    let markdown = MarkdownRenderer.answer(populated, question: "What color is the button?", pages: [], cap: 10_000)
    #expect(markdown.contains("# Image answer"))
    #expect(markdown.contains("## Question\nWhat color is the button?"))
    #expect(markdown.contains("## Answer\nThe button is blue."))
    #expect(markdown.contains("## Supporting evidence\n- Save Changes button is blue"))
    #expect(markdown.contains("- Confidence: high"))
    #expect(markdown.contains("- Caveat: Color may vary with display profile"))

    let empty = ImageAnswerGeneration(answer: "unknown", evidence: [], confidence: "low", caveats: [])
    let fallback = MarkdownRenderer.answer(empty, question: "Anything?", pages: [], cap: 10_000)
    #expect(fallback.contains("No direct supporting evidence was identified."))
}

@Test func comparisonRendersDifferencesAndCaveatFallbacks() {
    let populated = ImageComparisonGeneration(
        comparison: "Image 2 uses a darker theme.",
        differences: ["Image 1 has a blue header; image 2 has a black header."],
        caveats: ["Screenshots taken at different times."]
    )
    let markdown = MarkdownRenderer.comparison(populated, cap: 10_000)
    #expect(markdown.contains("## Comparison\nImage 2 uses a darker theme."))
    #expect(markdown.contains("### Specific differences\n- Image 1 has a blue header; image 2 has a black header."))
    #expect(markdown.contains("### Caveats\n- Screenshots taken at different times."))

    let empty = ImageComparisonGeneration(comparison: "Identical.", differences: [], caveats: [])
    let fallback = MarkdownRenderer.comparison(empty, cap: 10_000)
    #expect(fallback.contains("No meaningful differences were identified."))
    #expect(fallback.contains("### Caveats\nNone."))
}

@Test func ocrTextRendersSinglePageMultiPageAndEmptyStates() throws {
    let single = MarkdownRenderer.ocrText(
        pageTexts: [(1, [TextBlock(text: "Settings", confidence: 0.99, bounds: NormalizedBounds(x: 0, y: 0.9, width: 0.2, height: 0.05), region: "top-left", readingOrder: 1, isTitle: true)])],
        loaded: try loadedImage(),
        cap: 10_000
    )
    #expect(single.contains("# Extracted text"))
    #expect(single.contains("## Text\n- [1] Settings — top-left, confidence 0.99"))
    #expect(!single.contains("## Page 1"))

    let multi = MarkdownRenderer.ocrText(
        pageTexts: [
            (1, [TextBlock(text: "First", confidence: 0.9, bounds: NormalizedBounds(x: 0, y: 0, width: 0.1, height: 0.1), region: "bottom-left", readingOrder: 1, isTitle: false)]),
            (2, [])
        ],
        loaded: try loadedImage(pageCount: 2),
        cap: 10_000
    )
    #expect(multi.contains("## Page 1\n- [1] First"))
    #expect(multi.contains("## Page 2\nNo text detected."))
    #expect(!multi.contains("## Text\n"))
}

@Test func perceptionFallbackIncludesDegradedSections() throws {
    let markdown = MarkdownRenderer.perceptionFallback(
        pages: [try analyzedPage(1, texts: ["Start Trial"])],
        loaded: try loadedImage(),
        reason: "modelNotReady",
        detail: .standard,
        cap: 10_000
    )
    #expect(markdown.contains("# OCR-only image analysis"))
    #expect(markdown.contains("Apple Intelligence image understanding is unavailable (modelNotReady)"))
    #expect(markdown.contains("## Visible text\n- Start Trial"))
    #expect(markdown.contains("## Machine perception facts"))
    #expect(markdown.contains("### Page 1"))
    #expect(markdown.contains("OCR text in reading order:"))
    #expect(markdown.contains("## Confidence and caveats"))
    #expect(markdown.contains("Apple Vision framework only"))
}

@Test func availabilityRendersOptionalReasonAndRemediation() {
    let report = AvailabilityReport(
        status: "unavailable",
        osVersion: "27.0",
        systemModelAvailable: false,
        visionCapability: true,
        guidedGenerationCapability: false,
        contextSize: 4_096,
        reason: "appleIntelligenceNotEnabled",
        remediation: "Enable Apple Intelligence in System Settings.",
        serverVersion: "0.1.0"
    )
    let markdown = MarkdownRenderer.availability(report)
    #expect(markdown.contains("- Status: `unavailable`"))
    #expect(markdown.contains("- OS: 27.0"))
    #expect(markdown.contains("- System model available: no"))
    #expect(markdown.contains("- Vision capability: yes"))
    #expect(markdown.contains("- Guided generation: no"))
    #expect(markdown.contains("- Model context size: 4096 tokens"))
    #expect(markdown.contains("- Reason: `appleIntelligenceNotEnabled`"))
    #expect(markdown.contains("- Remediation: Enable Apple Intelligence in System Settings."))

    let minimal = AvailabilityReport(
        status: "available",
        osVersion: "27.0",
        systemModelAvailable: true,
        visionCapability: true,
        guidedGenerationCapability: true,
        contextSize: 4_096,
        reason: nil,
        remediation: nil,
        serverVersion: "0.1.0"
    )
    let minimalMarkdown = MarkdownRenderer.availability(minimal)
    #expect(minimalMarkdown.contains("- Status: `available`"))
    #expect(!minimalMarkdown.contains("- Reason:"))
    #expect(!minimalMarkdown.contains("- Remediation:"))
}

@Test func cappedTruncatesOnlyStringsAboveCap() {
    let long = String(repeating: "abcdefghij", count: 100)
    let truncated = MarkdownRenderer.capped(long, cap: 200)
    #expect(truncated.count < long.count)
    #expect(truncated.hasSuffix("\n\n[Output truncated to configured length cap.]\n"))
    #expect(truncated.hasPrefix(String(long.prefix(120))))

    let short = "short text"
    #expect(MarkdownRenderer.capped(short, cap: 200) == short)
    #expect(MarkdownRenderer.capped(String(repeating: "x", count: 200), cap: 200) == String(repeating: "x", count: 200))
}

@Test func cappedLeavesTinyCapsUntouched() {
    let long = String(repeating: "z", count: 500)
    #expect(MarkdownRenderer.capped(long, cap: 80) == long)
    #expect(MarkdownRenderer.capped(long, cap: 10) == long)
}

@Test func effectiveCapUsesDetailDefaultAsCeiling() {
    #expect(MarkdownRenderer.effectiveCap(10_000, detail: .brief) == DetailLevel.brief.defaultCharacterCap)
    #expect(MarkdownRenderer.effectiveCap(500, detail: .brief) == 500)
    #expect(MarkdownRenderer.effectiveCap(100_000, detail: .detailed) == DetailLevel.detailed.defaultCharacterCap)
}
