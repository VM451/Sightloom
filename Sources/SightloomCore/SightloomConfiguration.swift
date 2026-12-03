import Foundation

public struct SightloomConfiguration: Codable, Sendable, Equatable {
    public var defaultDetail: DetailLevel
    public var outputCharacterCap: Int
    public var ocrLanguages: [String]
    public var cacheEnabled: Bool
    public var cacheDirectory: String?
    public var cacheMaximumBytes: Int
    public var maximumInputBytes: Int
    public var maximumImageDimension: Int
    public var pdfPageLimit: Int
    public var batchImageLimit: Int
    public var allowedRoots: [String]
    public var loggingEnabled: Bool
    public var ocrFallbackWhenModelUnavailable: Bool
    public var includeImageAttachments: Bool

    public static let `default` = SightloomConfiguration()

    public init(
        defaultDetail: DetailLevel = .standard,
        outputCharacterCap: Int = 3_500,
        ocrLanguages: [String] = [],
        cacheEnabled: Bool = true,
        cacheDirectory: String? = nil,
        cacheMaximumBytes: Int = 200 * 1024 * 1024,
        maximumInputBytes: Int = 30 * 1024 * 1024,
        maximumImageDimension: Int = 2_048,
        pdfPageLimit: Int = 5,
        batchImageLimit: Int = 8,
        allowedRoots: [String] = [],
        loggingEnabled: Bool = false,
        ocrFallbackWhenModelUnavailable: Bool = true,
        includeImageAttachments: Bool = true
    ) {
        self.defaultDetail = defaultDetail
        self.outputCharacterCap = outputCharacterCap
        self.ocrLanguages = ocrLanguages
        self.cacheEnabled = cacheEnabled
        self.cacheDirectory = cacheDirectory
        self.cacheMaximumBytes = cacheMaximumBytes
        self.maximumInputBytes = maximumInputBytes
        self.maximumImageDimension = maximumImageDimension
        self.pdfPageLimit = pdfPageLimit
        self.batchImageLimit = batchImageLimit
        self.allowedRoots = allowedRoots
        self.loggingEnabled = loggingEnabled
        self.ocrFallbackWhenModelUnavailable = ocrFallbackWhenModelUnavailable
        self.includeImageAttachments = includeImageAttachments
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SightloomConfiguration()
        defaultDetail = try container.decodeIfPresent(DetailLevel.self, forKey: .defaultDetail) ?? defaults.defaultDetail
        outputCharacterCap = try container.decodeIfPresent(Int.self, forKey: .outputCharacterCap) ?? defaults.outputCharacterCap
        ocrLanguages = try container.decodeIfPresent([String].self, forKey: .ocrLanguages) ?? defaults.ocrLanguages
        cacheEnabled = try container.decodeIfPresent(Bool.self, forKey: .cacheEnabled) ?? defaults.cacheEnabled
        cacheDirectory = try container.decodeIfPresent(String.self, forKey: .cacheDirectory) ?? defaults.cacheDirectory
        cacheMaximumBytes = try container.decodeIfPresent(Int.self, forKey: .cacheMaximumBytes) ?? defaults.cacheMaximumBytes
        maximumInputBytes = try container.decodeIfPresent(Int.self, forKey: .maximumInputBytes) ?? defaults.maximumInputBytes
        maximumImageDimension = try container.decodeIfPresent(Int.self, forKey: .maximumImageDimension) ?? defaults.maximumImageDimension
        pdfPageLimit = try container.decodeIfPresent(Int.self, forKey: .pdfPageLimit) ?? defaults.pdfPageLimit
        batchImageLimit = try container.decodeIfPresent(Int.self, forKey: .batchImageLimit) ?? defaults.batchImageLimit
        allowedRoots = try container.decodeIfPresent([String].self, forKey: .allowedRoots) ?? defaults.allowedRoots
        loggingEnabled = try container.decodeIfPresent(Bool.self, forKey: .loggingEnabled) ?? defaults.loggingEnabled
        ocrFallbackWhenModelUnavailable = try container.decodeIfPresent(Bool.self, forKey: .ocrFallbackWhenModelUnavailable) ?? defaults.ocrFallbackWhenModelUnavailable
        includeImageAttachments = try container.decodeIfPresent(Bool.self, forKey: .includeImageAttachments) ?? defaults.includeImageAttachments
    }

    public static func load(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> SightloomConfiguration {
        if let inline = environment["SIGHTLOOM_CONFIG_JSON"], let data = inline.data(using: .utf8) {
            return try JSONDecoder().decode(SightloomConfiguration.self, from: data)
        }

        var candidates: [URL] = []
        if let explicit = environment["SIGHTLOOM_CONFIG"], !explicit.isEmpty {
            candidates.append(URL(fileURLWithPath: (explicit as NSString).expandingTildeInPath))
        }
        if let pluginData = environment["PLUGIN_DATA"], !pluginData.isEmpty {
            candidates.append(URL(fileURLWithPath: pluginData).appendingPathComponent("config.json"))
        }
        candidates.append(
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config", isDirectory: true)
                .appendingPathComponent("sightloom", isDirectory: true)
                .appendingPathComponent("config.json")
        )

        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            return try JSONDecoder().decode(SightloomConfiguration.self, from: data)
        }
        return .default
    }

    public var resolvedCacheDirectory: URL {
        if let cacheDirectory, !cacheDirectory.isEmpty {
            return URL(fileURLWithPath: (cacheDirectory as NSString).expandingTildeInPath, isDirectory: true)
        }
        if let pluginData = ProcessInfo.processInfo.environment["PLUGIN_DATA"], !pluginData.isEmpty {
            return URL(fileURLWithPath: pluginData, isDirectory: true).appendingPathComponent("cache", isDirectory: true)
        }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Sightloom", isDirectory: true)
    }

    public var resolvedAllowedRoots: [URL] {
        var roots = allowedRoots.map {
            URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
        }
        if roots.isEmpty {
            let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
            roots = [
                home,
                URL(fileURLWithPath: "/Volumes", isDirectory: true),
                URL(fileURLWithPath: "/tmp", isDirectory: true),
                URL(fileURLWithPath: "/private/tmp", isDirectory: true),
                URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true).standardizedFileURL
            ]
            let temporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).standardizedFileURL
            roots.append(temporary)
        }
        return roots.map { $0.resolvingSymlinksInPath() }
    }
}
