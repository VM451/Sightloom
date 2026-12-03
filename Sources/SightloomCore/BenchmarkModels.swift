import Foundation

public struct BenchmarkManifest: Codable, Sendable {
    public var version: Int
    public var description: String?
    public var categories: [String]
    public var cases: [BenchmarkCase]

    public init(version: Int, description: String? = nil, categories: [String], cases: [BenchmarkCase]) {
        self.version = version
        self.description = description
        self.categories = categories
        self.cases = cases
    }
}

public struct BenchmarkCase: Codable, Sendable {
    public var id: String
    public var category: String
    public var path: String
    public var referenceText: [String]
    public var referenceFacts: [String]
    public var questions: [BenchmarkQuestion]
    public var forbiddenClaims: [String]

    public init(
        id: String,
        category: String,
        path: String,
        referenceText: [String],
        referenceFacts: [String],
        questions: [BenchmarkQuestion],
        forbiddenClaims: [String]
    ) {
        self.id = id
        self.category = category
        self.path = path
        self.referenceText = referenceText
        self.referenceFacts = referenceFacts
        self.questions = questions
        self.forbiddenClaims = forbiddenClaims
    }
}

public struct BenchmarkQuestion: Codable, Sendable {
    public var question: String
    public var expectedKeywords: [String]

    public init(question: String, expectedKeywords: [String]) {
        self.question = question
        self.expectedKeywords = expectedKeywords
    }
}

public struct BenchmarkOptions: Sendable {
    public var limit: Int?
    public var category: String?
    public var detail: DetailLevel
    public var includeGeneration: Bool
    public var includeQuestions: Bool

    public init(
        limit: Int? = nil,
        category: String? = nil,
        detail: DetailLevel = .standard,
        includeGeneration: Bool = true,
        includeQuestions: Bool = true
    ) {
        self.limit = limit
        self.category = category
        self.detail = detail
        self.includeGeneration = includeGeneration
        self.includeQuestions = includeQuestions
    }
}

public struct BenchmarkReport: Codable, Sendable {
    public var manifestPath: String
    public var detail: DetailLevel
    public var includeGeneration: Bool
    public var includeQuestions: Bool
    public var caseResults: [BenchmarkCaseResult]
    public var summary: BenchmarkSummary

    public init(
        manifestPath: String,
        detail: DetailLevel,
        includeGeneration: Bool,
        includeQuestions: Bool,
        caseResults: [BenchmarkCaseResult],
        summary: BenchmarkSummary
    ) {
        self.manifestPath = manifestPath
        self.detail = detail
        self.includeGeneration = includeGeneration
        self.includeQuestions = includeQuestions
        self.caseResults = caseResults
        self.summary = summary
    }
}

public struct BenchmarkCaseResult: Codable, Sendable {
    public var id: String
    public var category: String
    public var path: String
    public var error: String?
    public var ocrCharacterAccuracy: Double?
    public var ocrLatencyMilliseconds: Int?
    public var descriptionFactCoverage: Double?
    public var descriptionLatencyMilliseconds: Int?
    public var forbiddenClaimHits: [String]
    public var questionResults: [BenchmarkQuestionResult]
    public var questionAccuracy: Double?
    public var meanQuestionLatencyMilliseconds: Int?

    public init(
        id: String,
        category: String,
        path: String,
        error: String? = nil,
        ocrCharacterAccuracy: Double? = nil,
        ocrLatencyMilliseconds: Int? = nil,
        descriptionFactCoverage: Double? = nil,
        descriptionLatencyMilliseconds: Int? = nil,
        forbiddenClaimHits: [String] = [],
        questionResults: [BenchmarkQuestionResult] = [],
        questionAccuracy: Double? = nil,
        meanQuestionLatencyMilliseconds: Int? = nil
    ) {
        self.id = id
        self.category = category
        self.path = path
        self.error = error
        self.ocrCharacterAccuracy = ocrCharacterAccuracy
        self.ocrLatencyMilliseconds = ocrLatencyMilliseconds
        self.descriptionFactCoverage = descriptionFactCoverage
        self.descriptionLatencyMilliseconds = descriptionLatencyMilliseconds
        self.forbiddenClaimHits = forbiddenClaimHits
        self.questionResults = questionResults
        self.questionAccuracy = questionAccuracy
        self.meanQuestionLatencyMilliseconds = meanQuestionLatencyMilliseconds
    }
}

public struct BenchmarkQuestionResult: Codable, Sendable {
    public var question: String
    public var expectedKeywords: [String]
    public var correct: Bool
    public var latencyMilliseconds: Int
    public var answerExcerpt: String
    public var error: String?

    public init(
        question: String,
        expectedKeywords: [String],
        correct: Bool,
        latencyMilliseconds: Int,
        answerExcerpt: String,
        error: String? = nil
    ) {
        self.question = question
        self.expectedKeywords = expectedKeywords
        self.correct = correct
        self.latencyMilliseconds = latencyMilliseconds
        self.answerExcerpt = answerExcerpt
        self.error = error
    }
}

public struct BenchmarkSummary: Codable, Sendable {
    public var totalCases: Int
    public var completedCases: Int
    public var errorCases: Int
    public var meanOCRCharacterAccuracy: Double?
    public var meanDescriptionFactCoverage: Double?
    public var meanQuestionAccuracy: Double?
    public var hallucinationRate: Double?
    public var medianOCRLatencyMilliseconds: Int?
    public var medianDescriptionLatencyMilliseconds: Int?
    public var medianQuestionLatencyMilliseconds: Int?
    public var p95DescriptionLatencyMilliseconds: Int?
    public var p95QuestionLatencyMilliseconds: Int?

    public init(
        totalCases: Int,
        completedCases: Int,
        errorCases: Int,
        meanOCRCharacterAccuracy: Double?,
        meanDescriptionFactCoverage: Double?,
        meanQuestionAccuracy: Double?,
        hallucinationRate: Double?,
        medianOCRLatencyMilliseconds: Int?,
        medianDescriptionLatencyMilliseconds: Int?,
        medianQuestionLatencyMilliseconds: Int?,
        p95DescriptionLatencyMilliseconds: Int?,
        p95QuestionLatencyMilliseconds: Int?
    ) {
        self.totalCases = totalCases
        self.completedCases = completedCases
        self.errorCases = errorCases
        self.meanOCRCharacterAccuracy = meanOCRCharacterAccuracy
        self.meanDescriptionFactCoverage = meanDescriptionFactCoverage
        self.meanQuestionAccuracy = meanQuestionAccuracy
        self.hallucinationRate = hallucinationRate
        self.medianOCRLatencyMilliseconds = medianOCRLatencyMilliseconds
        self.medianDescriptionLatencyMilliseconds = medianDescriptionLatencyMilliseconds
        self.medianQuestionLatencyMilliseconds = medianQuestionLatencyMilliseconds
        self.p95DescriptionLatencyMilliseconds = p95DescriptionLatencyMilliseconds
        self.p95QuestionLatencyMilliseconds = p95QuestionLatencyMilliseconds
    }
}
