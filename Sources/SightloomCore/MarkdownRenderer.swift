import Foundation

enum MarkdownRenderer {
    static func imageDescription(
        _ generation: ImageDescriptionGeneration,
        pages: [AnalyzedPage],
        loaded: LoadedImage,
        detail: DetailLevel,
        cap: Int
    ) -> String {
        var sections: [String] = []
        sections.append("# Image description")
        sections.append("## Overview\n\(generation.overview)")
        sections.append("## Visible text\n\(visibleText(for: pages))")
        if !generation.elements.isEmpty {
            sections.append("## Elements\n" + bullets(generation.elements))
        }
        if !generation.visualDetails.isEmpty {
            sections.append("## Colors, layout, and style\n" + bullets(generation.visualDetails))
        }
        sections.append("## Confidence and caveats\n" + confidenceAndCaveats(confidence: generation.confidence, caveats: generation.caveats))
        sections.append(metadata(loaded: loaded, detail: detail, modelUsed: true))
        return capped(sections.joined(separator: "\n\n"), cap: effectiveCap(cap, detail: detail))
    }

    static func uiDescription(
        _ generation: UIDescriptionGeneration,
        pages: [AnalyzedPage],
        loaded: LoadedImage,
        detail: DetailLevel,
        cap: Int
    ) -> String {
        var sections: [String] = []
        sections.append("# UI description")
        sections.append("## Overview\n\(generation.overview)")
        sections.append("## Visible text\n\(visibleText(for: pages))")
        if !generation.components.isEmpty {
            sections.append("## Component hierarchy\n" + bullets(generation.components))
        }
        if !generation.layout.isEmpty {
            sections.append("## Layout and spacing\n" + bullets(generation.layout))
        }
        if !generation.style.isEmpty {
            sections.append("## Colors and style\n" + bullets(generation.style))
        }
        if !generation.issues.isEmpty {
            sections.append("## Visible errors and states\n" + bullets(generation.issues))
        }
        sections.append("## Confidence and caveats\n" + confidenceAndCaveats(confidence: generation.confidence, caveats: generation.caveats))
        sections.append(metadata(loaded: loaded, detail: detail, modelUsed: true))
        return capped(sections.joined(separator: "\n\n"), cap: effectiveCap(cap, detail: detail))
    }

    static func answer(
        _ generation: ImageAnswerGeneration,
        question: String,
        pages: [AnalyzedPage],
        cap: Int
    ) -> String {
        let markdown = """
        # Image answer

        ## Question
        \(question)

        ## Answer
        \(generation.answer)

        ## Supporting evidence
        \(generation.evidence.isEmpty ? "No direct supporting evidence was identified." : bullets(generation.evidence))

        ## Confidence and caveats
        \(confidenceAndCaveats(confidence: generation.confidence, caveats: generation.caveats))
        """
        return capped(markdown, cap: cap)
    }

    static func comparison(
        _ generation: ImageComparisonGeneration,
        cap: Int
    ) -> String {
        let markdown = """
        ## Comparison
        \(generation.comparison)

        ### Specific differences
        \(generation.differences.isEmpty ? "No meaningful differences were identified." : bullets(generation.differences))

        ### Caveats
        \(generation.caveats.isEmpty ? "None." : bullets(generation.caveats))
        """
        return capped(markdown, cap: cap)
    }

    static func ocrText(pageTexts: [(pageNumber: Int, blocks: [TextBlock])], loaded: LoadedImage, cap: Int) -> String {
        var sections: [String] = ["# Extracted text"]
        for page in pageTexts {
            let title = pageTexts.count == 1 ? "## Text" : "## Page \(page.pageNumber)"
            if page.blocks.isEmpty {
                sections.append("\(title)\nNo text detected.")
            } else {
                let lines = page.blocks.map { block in
                    "- [\(block.readingOrder)] \(block.text) — \(block.region), confidence \(String(format: "%.2f", block.confidence))"
                }
                sections.append("\(title)\n" + lines.joined(separator: "\n"))
            }
        }
        sections.append(metadata(loaded: loaded, detail: nil, modelUsed: false))
        return capped(sections.joined(separator: "\n\n"), cap: cap)
    }

    static func perceptionFallback(
        pages: [AnalyzedPage],
        loaded: LoadedImage,
        reason: String,
        detail: DetailLevel,
        cap: Int
    ) -> String {
        var facts: [String] = []
        for page in pages {
            facts.append("### Page \(page.page.pageNumber)\n" + page.perception.compactSummary(maximumTextBlocks: 45))
        }
        let markdown = """
        # OCR-only image analysis

        ## Overview
        Apple Intelligence image understanding is unavailable (\(reason)), so this is a degraded Vision-framework-only result. It contains machine-extracted facts but no full visual reasoning.

        ## Visible text
        \(visibleText(for: pages))

        ## Machine perception facts
        \(facts.joined(separator: "\n\n"))

        ## Confidence and caveats
        - Confidence: low for visual meaning, high for OCR text where OCR confidence is high.
        - Objects, layout relationships, styling, and UI semantics may be incomplete.
        - Enable Apple Intelligence or wait for the system model to become ready, then retry for a full description.

        \(metadata(loaded: loaded, detail: detail, modelUsed: false))
        """
        return capped(markdown, cap: cap)
    }

    static func availability(_ report: AvailabilityReport) -> String {
        """
        # Sightloom availability

        - Status: `\(report.status)`
        - OS: \(report.osVersion)
        - System model available: \(report.systemModelAvailable ? "yes" : "no")
        - Vision capability: \(report.visionCapability ? "yes" : "no")
        - Guided generation: \(report.guidedGenerationCapability ? "yes" : "no")
        - Model context size: \(report.contextSize) tokens
        - Server version: \(report.serverVersion)
        \(report.reason.map { "- Reason: `\($0)`" } ?? "")
        \(report.remediation.map { "- Remediation: \($0)" } ?? "")
        """
    }

    static func visibleText(for pages: [AnalyzedPage]) -> String {
        let lines = pages.flatMap { page in
            page.perception.visibleTextLines.map { line in
                pages.count == 1 ? "- \(line)" : "- [page \(page.page.pageNumber)] \(line)"
            }
        }
        return lines.isEmpty ? "No text detected." : lines.joined(separator: "\n")
    }

    static func bullets(_ items: [String]) -> String {
        items.map { "- \($0)" }.joined(separator: "\n")
    }

    static func confidenceAndCaveats(confidence: String, caveats: [String]) -> String {
        var lines = ["- Confidence: \(confidence)"]
        lines.append(contentsOf: caveats.map { "- Caveat: \($0)" })
        return lines.joined(separator: "\n")
    }

    static func metadata(loaded: LoadedImage, detail: DetailLevel?, modelUsed: Bool) -> String {
        var lines = ["## Metadata"]
        lines.append("- Source: \(loaded.sourceDescription)")
        lines.append("- Format: \(loaded.formatIdentifier), \(loaded.byteCount) bytes, \(loaded.pages.count) page(s)")
        if let width = loaded.originalPixelWidth, let height = loaded.originalPixelHeight {
            lines.append("- Original pixels: \(width)x\(height)\(loaded.downscaled ? ", downscaled for analysis" : "")")
        }
        if let detail { lines.append("- Detail: \(detail.rawValue)") }
        lines.append("- Analysis: \(modelUsed ? "Apple Intelligence multimodal model plus Vision framework" : "Apple Vision framework only")")
        return lines.joined(separator: "\n")
    }

    static func effectiveCap(_ configuredCap: Int, detail: DetailLevel) -> Int {
        min(configuredCap, detail.defaultCharacterCap)
    }

    static func capped(_ markdown: String, cap: Int) -> String {
        guard markdown.count > cap, cap > 80 else { return markdown }
        let end = markdown.index(markdown.startIndex, offsetBy: cap - 80)
        return String(markdown[..<end]) + "\n\n[Output truncated to configured length cap.]\n"
    }
}
