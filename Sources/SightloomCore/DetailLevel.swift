import Foundation

public enum DetailLevel: String, Codable, Sendable, CaseIterable {
    case brief
    case standard
    case detailed

    public var maximumResponseTokens: Int {
        switch self {
        case .brief: 360
        case .standard: 640
        case .detailed: 900
        }
    }

    public var defaultCharacterCap: Int {
        switch self {
        case .brief: 1_400
        case .standard: 3_000
        case .detailed: 5_500
        }
    }
}

public struct AvailabilityReport: Codable, Sendable, Equatable {
    public var status: String
    public var osVersion: String
    public var systemModelAvailable: Bool
    public var visionCapability: Bool
    public var guidedGenerationCapability: Bool
    public var contextSize: Int
    public var reason: String?
    public var remediation: String?
    public var serverVersion: String

    public init(
        status: String,
        osVersion: String,
        systemModelAvailable: Bool,
        visionCapability: Bool,
        guidedGenerationCapability: Bool,
        contextSize: Int,
        reason: String?,
        remediation: String?,
        serverVersion: String
    ) {
        self.status = status
        self.osVersion = osVersion
        self.systemModelAvailable = systemModelAvailable
        self.visionCapability = visionCapability
        self.guidedGenerationCapability = guidedGenerationCapability
        self.contextSize = contextSize
        self.reason = reason
        self.remediation = remediation
        self.serverVersion = serverVersion
    }
}


public struct LanguageUsageMetrics: Codable, Sendable, Equatable {
    public var inputTokens: Int
    public var cachedInputTokens: Int
    public var outputTokens: Int
    public var reasoningOutputTokens: Int

    public init(inputTokens: Int, cachedInputTokens: Int, outputTokens: Int, reasoningOutputTokens: Int) {
        self.inputTokens = inputTokens
        self.cachedInputTokens = cachedInputTokens
        self.outputTokens = outputTokens
        self.reasoningOutputTokens = reasoningOutputTokens
    }
}

public struct SightloomToolResult: Codable, Sendable, Equatable {
    public var markdown: String
    public var cached: Bool
    public var durationMilliseconds: Int
    public var pageCount: Int
    public var modelUsed: Bool
    public var warnings: [String]
    public var perceptionMilliseconds: Int?
    public var languageMilliseconds: Int?
    public var languageUsage: LanguageUsageMetrics?

    public init(
        markdown: String,
        cached: Bool,
        durationMilliseconds: Int,
        pageCount: Int,
        modelUsed: Bool,
        warnings: [String] = [],
        perceptionMilliseconds: Int? = nil,
        languageMilliseconds: Int? = nil,
        languageUsage: LanguageUsageMetrics? = nil
    ) {
        self.markdown = markdown
        self.cached = cached
        self.durationMilliseconds = durationMilliseconds
        self.pageCount = pageCount
        self.modelUsed = modelUsed
        self.warnings = warnings
        self.perceptionMilliseconds = perceptionMilliseconds
        self.languageMilliseconds = languageMilliseconds
        self.languageUsage = languageUsage
    }
}
