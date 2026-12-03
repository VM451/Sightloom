import Foundation

public struct BenchmarkRunner: Sendable {
    public var service: SightloomService

    public init(service: SightloomService) {
        self.service = service
    }

    public func loadManifest(at url: URL) throws -> BenchmarkManifest {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(BenchmarkManifest.self, from: data)
    }

    public func run(manifestURL: URL, options: BenchmarkOptions) async throws -> BenchmarkReport {
        let manifest = try loadManifest(at: manifestURL)
        let baseURL = manifestURL.deletingLastPathComponent()
        var selected = manifest.cases
        if let category = options.category {
            selected = selected.filter { $0.category == category }
        }
        if let limit = options.limit {
            selected = Array(selected.prefix(max(0, limit)))
        }

        var results: [BenchmarkCaseResult] = []
        results.reserveCapacity(selected.count)
        for benchmarkCase in selected {
            let imageURL = baseURL.appendingPathComponent(benchmarkCase.path)
            let result = await runCase(
                benchmarkCase,
                imagePath: imageURL.path,
                options: options
            )
            results.append(result)
        }

        return BenchmarkReport(
            manifestPath: manifestURL.path,
            detail: options.detail,
            includeGeneration: options.includeGeneration,
            includeQuestions: options.includeQuestions,
            caseResults: results,
            summary: summarize(results, totalCases: selected.count)
        )
    }

    public func runCase(
        _ benchmarkCase: BenchmarkCase,
        imagePath: String,
        options: BenchmarkOptions
    ) async -> BenchmarkCaseResult {
        var output = BenchmarkCaseResult(
            id: benchmarkCase.id,
            category: benchmarkCase.category,
            path: imagePath
        )

        do {
            let ocr = try await service.extractText(.path(imagePath), languages: nil)
            let lines = Self.extractedOCRLines(from: ocr.markdown)
            output.ocrCharacterAccuracy = mean(
                benchmarkCase.referenceText.map { reference in
                    Self.bestNormalizedSimilarity(reference: reference, candidates: lines + [lines.joined(separator: " ")])
                }
            )
            output.ocrLatencyMilliseconds = ocr.durationMilliseconds
        } catch {
            output.error = error.localizedDescription
            return output
        }

        guard options.includeGeneration else {
            return output
        }

        var descriptionMarkdown = ""
        do {
            let description: SightloomToolResult
            if ["ui-screenshots", "mockups", "error-dialogs"].contains(benchmarkCase.category) {
                description = try await service.describeUI(.path(imagePath), detail: options.detail, focus: nil)
            } else {
                description = try await service.describeImage(.path(imagePath), detail: options.detail, focus: nil)
            }
            descriptionMarkdown = description.markdown
            output.descriptionLatencyMilliseconds = description.durationMilliseconds
            output.descriptionFactCoverage = mean(
                benchmarkCase.referenceFacts.map { Self.factMatchScore(fact: $0, text: descriptionMarkdown) }
            )
            output.forbiddenClaimHits = benchmarkCase.forbiddenClaims.filter {
                Self.containsNormalizedPhrase($0, in: descriptionMarkdown)
            }
        } catch {
            output.error = error.localizedDescription
            return output
        }

        guard options.includeQuestions else {
            return output
        }

        var questionResults: [BenchmarkQuestionResult] = []
        for question in benchmarkCase.questions {
            do {
                let answer = try await service.askAboutImage(
                    .path(imagePath),
                    question: question.question,
                    detail: options.detail
                )
                let correct = question.expectedKeywords.contains {
                    Self.containsNormalizedPhrase($0, in: answer.markdown)
                }
                questionResults.append(
                    BenchmarkQuestionResult(
                        question: question.question,
                        expectedKeywords: question.expectedKeywords,
                        correct: correct,
                        latencyMilliseconds: answer.durationMilliseconds,
                        answerExcerpt: String(answer.markdown.prefix(500))
                    )
                )
            } catch {
                questionResults.append(
                    BenchmarkQuestionResult(
                        question: question.question,
                        expectedKeywords: question.expectedKeywords,
                        correct: false,
                        latencyMilliseconds: 0,
                        answerExcerpt: "",
                        error: error.localizedDescription
                    )
                )
            }
        }
        output.questionResults = questionResults
        if !questionResults.isEmpty {
            output.questionAccuracy = mean(questionResults.map { $0.correct ? 1.0 : 0.0 })
            output.meanQuestionLatencyMilliseconds = Int(mean(questionResults.map { Double($0.latencyMilliseconds) }).rounded())
        }
        return output
    }

    public func summarize(_ results: [BenchmarkCaseResult], totalCases: Int) -> BenchmarkSummary {
        let ocrAccuracies = results.compactMap(\.ocrCharacterAccuracy)
        let factCoverages = results.compactMap(\.descriptionFactCoverage)
        let questionAccuracies = results.compactMap(\.questionAccuracy)
        let generated = results.filter { $0.descriptionFactCoverage != nil }
        let hallucinated = generated.filter { !$0.forbiddenClaimHits.isEmpty }
        return BenchmarkSummary(
            totalCases: totalCases,
            completedCases: results.filter { $0.error == nil }.count,
            errorCases: results.filter { $0.error != nil }.count,
            meanOCRCharacterAccuracy: meanOrNil(ocrAccuracies),
            meanDescriptionFactCoverage: meanOrNil(factCoverages),
            meanQuestionAccuracy: meanOrNil(questionAccuracies),
            hallucinationRate: generated.isEmpty ? nil : Double(hallucinated.count) / Double(generated.count),
            medianOCRLatencyMilliseconds: median(results.compactMap(\.ocrLatencyMilliseconds)),
            medianDescriptionLatencyMilliseconds: median(results.compactMap(\.descriptionLatencyMilliseconds)),
            medianQuestionLatencyMilliseconds: median(results.flatMap { $0.questionResults.map(\.latencyMilliseconds) }.filter { $0 > 0 }),
            p95DescriptionLatencyMilliseconds: percentile95(results.compactMap(\.descriptionLatencyMilliseconds)),
            p95QuestionLatencyMilliseconds: percentile95(results.flatMap { $0.questionResults.map(\.latencyMilliseconds) }.filter { $0 > 0 })
        )
    }

    public static func extractedOCRLines(from markdown: String) -> [String] {
        markdown.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("- ["), let closing = line.firstIndex(of: "]") else { return nil }
            let afterNumber = line.index(after: closing)
            guard afterNumber < line.endIndex else { return nil }
            var value = String(line[afterNumber...]).trimmingCharacters(in: .whitespaces)
            if let separator = value.range(of: " — ") {
                value = String(value[..<separator.lowerBound])
            }
            return value.isEmpty ? nil : value
        }
    }

    public static func bestNormalizedSimilarity(reference: String, candidates: [String]) -> Double {
        let normalizedReference = normalized(reference)
        guard !normalizedReference.isEmpty else { return 1 }
        return candidates.map { candidate in
            let normalizedCandidate = normalized(candidate)
            if normalizedCandidate.isEmpty { return 0.0 }
            if normalizedCandidate == normalizedReference { return 1.0 }
            if normalizedCandidate.contains(normalizedReference) || normalizedReference.contains(normalizedCandidate) {
                return Double(min(normalizedCandidate.count, normalizedReference.count)) / Double(max(normalizedCandidate.count, normalizedReference.count))
            }
            let distance = levenshtein(Array(normalizedReference), Array(normalizedCandidate))
            return max(0, 1 - Double(distance) / Double(max(normalizedReference.count, normalizedCandidate.count)))
        }.max() ?? 0
    }

    public static func factMatchScore(fact: String, text: String) -> Double {
        if containsNormalizedPhrase(fact, in: text) { return 1 }
        let factTokens = significantTokens(fact)
        guard !factTokens.isEmpty else { return 0 }
        let textTokens = Set(significantTokens(text, keepStopWords: true))
        let matches = factTokens.filter { textTokens.contains($0) }.count
        return Double(matches) / Double(factTokens.count)
    }

    public static func containsNormalizedPhrase(_ phrase: String, in text: String) -> Bool {
        let needle = normalized(phrase)
        let haystack = normalized(text)
        guard !needle.isEmpty, !haystack.isEmpty else { return false }
        return (" " + haystack + " ").contains(" " + needle + " ")
    }

    public static func normalized(_ text: String) -> String {
        text.lowercased()
            .map { character -> Character in
                character.isLetter || character.isNumber ? character : " "
            }
            .reduce(into: "") { partial, character in
                if character == " ", partial.last == " " { return }
                partial.append(character)
            }
            .trimmingCharacters(in: .whitespaces)
    }

    private static func significantTokens(_ text: String, keepStopWords: Bool = false) -> [String] {
        let stopWords: Set<String> = ["the", "a", "an", "is", "are", "of", "to", "in", "on", "and", "or", "says", "shown", "visible"]
        return normalized(text)
            .split(separator: " ")
            .map(String.init)
            .filter { token in
                token.count > 1 && (keepStopWords || !stopWords.contains(token))
            }
    }

    private static func levenshtein(_ source: [Character], _ target: [Character]) -> Int {
        if source.isEmpty { return target.count }
        if target.isEmpty { return source.count }
        var previous = Array(0...target.count)
        for (sourceIndex, sourceCharacter) in source.enumerated() {
            var current = [sourceIndex + 1]
            current.reserveCapacity(target.count + 1)
            for (targetIndex, targetCharacter) in target.enumerated() {
                let substitution = previous[targetIndex] + (sourceCharacter == targetCharacter ? 0 : 1)
                let insertion = current[targetIndex] + 1
                let deletion = previous[targetIndex + 1] + 1
                current.append(min(substitution, insertion, deletion))
            }
            previous = current
        }
        return previous[target.count]
    }

    private func meanOrNil(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : mean(values)
    }

    private func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        if sorted.count.isMultiple(of: 2) {
            return Int((Double(sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2).rounded())
        }
        return sorted[sorted.count / 2]
    }

    private func percentile95(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let index = min(sorted.count - 1, Int((Double(sorted.count) * 0.95).rounded(.up)) - 1)
        return sorted[max(0, index)]
    }
}

private func mean(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    return values.reduce(0, +) / Double(values.count)
}
