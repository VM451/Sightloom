import Foundation
import Testing
@testable import SightloomCore

@Test func benchmarkManifestContainsOneHundredGroundTruthCases() throws {
    let testsDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let url = testsDirectory
        .deletingLastPathComponent()
        .appendingPathComponent("Benchmarks/Corpus/benchmark.json")
    let manifest = try JSONDecoder().decode(BenchmarkManifest.self, from: Data(contentsOf: url))
    #expect(manifest.cases.count == 100)
    #expect(Set(manifest.cases.map(\.category)).count == 7)
    #expect(manifest.cases.allSatisfy { !$0.referenceText.isEmpty && !$0.referenceFacts.isEmpty && $0.questions.count >= 2 })
}

@Test func benchmarkOCRParsingExtractsReadableLines() {
    let markdown = """
    # Extracted text

    ## Text
    - [1] Settings — top-left, confidence 1.00
    - [2] Save Changes — bottom-center, confidence 1.00

    ## Metadata
    """
    #expect(BenchmarkRunner.extractedOCRLines(from: markdown) == ["Settings", "Save Changes"])
}

@Test func benchmarkTextSimilarityToleratesSmallOCRErrors() {
    let exact = BenchmarkRunner.bestNormalizedSimilarity(
        reference: "Allow Notifications",
        candidates: ["Allow Notifications"]
    )
    let typo = BenchmarkRunner.bestNormalizedSimilarity(
        reference: "Allow Notifications",
        candidates: ["Allow Notificatlons"]
    )
    let unrelated = BenchmarkRunner.bestNormalizedSimilarity(
        reference: "Allow Notifications",
        candidates: ["Cancel"]
    )
    #expect(exact == 1)
    #expect(typo > 0.9)
    #expect(unrelated < 0.5)
}

@Test func forbiddenPhraseMatchingRespectsWordBoundaries() {
    #expect(!BenchmarkRunner.containsNormalizedPhrase("red", in: "The text is centered in the image"))
    #expect(BenchmarkRunner.containsNormalizedPhrase("red", in: "The button is red"))
    #expect(BenchmarkRunner.containsNormalizedPhrase("Cancel Changes", in: "A Cancel Changes button appears"))
}

@Test func benchmarkSummaryComputesRatesAndLatencyPercentiles() {
    let result = BenchmarkCaseResult(
        id: "case",
        category: "ui-screenshots",
        path: "/tmp/case.png",
        ocrCharacterAccuracy: 0.95,
        ocrLatencyMilliseconds: 100,
        descriptionFactCoverage: 0.8,
        descriptionLatencyMilliseconds: 5_000,
        forbiddenClaimHits: ["red"],
        questionResults: [
            BenchmarkQuestionResult(question: "q", expectedKeywords: ["a"], correct: true, latencyMilliseconds: 4_000, answerExcerpt: "a")
        ],
        questionAccuracy: 1,
        meanQuestionLatencyMilliseconds: 4_000
    )
    let runner = BenchmarkRunner(service: SightloomService(configuration: SightloomConfiguration(cacheEnabled: false)))
    let summary = runner.summarize([result], totalCases: 1)
    #expect(summary.meanOCRCharacterAccuracy == 0.95)
    #expect(summary.meanDescriptionFactCoverage == 0.8)
    #expect(summary.hallucinationRate == 1)
    #expect(summary.medianDescriptionLatencyMilliseconds == 5_000)
    #expect(summary.p95QuestionLatencyMilliseconds == 4_000)
}
