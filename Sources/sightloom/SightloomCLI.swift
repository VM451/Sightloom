import ArgumentParser
import Foundation
import SightloomCore
import SightloomMCP

@main
struct SightloomCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sightloom",
        abstract: "On-device image understanding for MCP-compatible coding agents.",
        version: SightloomService.version,
        subcommands: [
            ServeCommand.self,
            DescribeImageCommand.self,
            ExtractTextCommand.self,
            AskAboutImageCommand.self,
            DescribeUICommand.self,
            DescribeImagesCommand.self,
            CheckAvailabilityCommand.self,
            ClearCacheCommand.self,
            PrewarmCommand.self,
            BenchmarkCommand.self
        ],
        defaultSubcommand: ServeCommand.self
    )
}

enum CLISupport {
    static func service() throws -> SightloomService {
        try SightloomService(configuration: SightloomConfiguration.load())
    }

    static func detail(_ raw: String?) throws -> DetailLevel? {
        guard let raw else { return nil }
        guard let detail = DetailLevel(rawValue: raw) else {
            throw ValidationError("detail must be one of: brief, standard, detailed")
        }
        return detail
    }

    static func emit(_ result: SightloomToolResult, json: Bool) throws {
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(result)
            print(String(decoding: data, as: UTF8.self))
        } else {
            print(result.markdown)
            if !result.warnings.isEmpty {
                writeStandardError("Warnings:\n" + result.warnings.map { "- \($0)" }.joined(separator: "\n") + "\n")
            }
        }
    }

    static func emitAvailability(_ report: AvailabilityReport, json: Bool) throws {
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } else {
            print("""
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
            """)
        }
    }

    static func writeStandardError(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }
}
