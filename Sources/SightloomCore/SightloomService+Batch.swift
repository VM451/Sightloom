import CoreGraphics
import Foundation

extension SightloomService {
    public func describeImages(
        _ inputs: [ImageInput],
        detail requestedDetail: DetailLevel? = nil,
        includeComparison: Bool = false
    ) async throws -> SightloomToolResult {
        guard inputs.count <= configuration.batchImageLimit else {
            throw SightloomError.tooManyImages(maximum: configuration.batchImageLimit)
        }
        let detail = requestedDetail ?? configuration.defaultDetail
        let started = Date()
        var sections: [String] = ["# Batch image descriptions"]
        var warnings: [String] = []
        var totalPages = 0
        var anyModel = false
        var allCached = true
        var successfulFacts: [String] = []

        for (index, input) in inputs.enumerated() {
            do {
                let result = try await describeImage(input, detail: detail)
                totalPages += result.pageCount
                anyModel = anyModel || result.modelUsed
                allCached = allCached && result.cached
                warnings.append(contentsOf: result.warnings)
                successfulFacts.append("Image \(index + 1):\n" + String(result.markdown.prefix(1_800)))
                sections.append("## Image \(index + 1)\n" + result.markdown)
            } catch {
                allCached = false
                sections.append("## Image \(index + 1)\nError: \(error.localizedDescription)")
                warnings.append("Image \(index + 1) failed: \(error.localizedDescription)")
            }
        }

        if includeComparison && successfulFacts.count > 1 {
            do {
                var comparisonInputs: [(label: String, image: CGImage)] = []
                for (index, input) in inputs.enumerated() {
                    if let loaded = try? loader.load(input), let first = loaded.pages.first {
                        comparisonInputs.append(("image \(index + 1)", first.cgImage))
                    }
                }
                if comparisonInputs.count > 1 {
                    let facts = successfulFacts.joined(separator: "\n---\n")
                    let generation = try await languageAnalyzer.compareImages(inputs: comparisonInputs, facts: facts, detail: detail).generation
                    sections.append(MarkdownRenderer.comparison(generation, cap: configuration.outputCharacterCap))
                    anyModel = true
                }
            } catch {
                warnings.append("Comparison failed: \(error.localizedDescription)")
                sections.append("## Comparison\nComparison failed: \(error.localizedDescription)")
            }
        }

        let markdown = MarkdownRenderer.capped(sections.joined(separator: "\n\n"), cap: configuration.outputCharacterCap * 2)
        return result(
            markdown: markdown,
            cached: allCached,
            started: started,
            pageCount: totalPages,
            modelUsed: anyModel,
            warnings: warnings
        )
    }

}
