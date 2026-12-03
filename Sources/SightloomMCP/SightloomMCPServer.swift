import Foundation
import MCP
import SightloomCore

public enum SightloomMCPServer {
    public static func makeServer(service: SightloomService) async -> Server {
        let server = Server(
            name: "sightloom",
            version: SightloomService.version,
            title: "Sightloom On-Device Vision",
            instructions: "Sightloom analyzes images entirely on-device. Use its tools whenever a user supplies or references an image that the primary model cannot directly inspect. Prefer paths over base64.",
            capabilities: Server.Capabilities(tools: .init(listChanged: false)),
            configuration: .strict
        )

        await server.withMethodHandler(ListTools.self) { _ in
            .init(tools: SightloomToolCatalog.all)
        }

        await server.withMethodHandler(CallTool.self) { parameters in
            do {
                switch parameters.name {
                case "describe_image":
                    let input = try ToolArguments.imageInput(from: parameters.arguments)
                    let result = try await service.describeImage(
                        input,
                        detail: try ToolArguments.detail(from: parameters.arguments),
                        focus: ToolArguments.string("focus", in: parameters.arguments)
                    )
                    return toolResult(result)
                case "extract_text":
                    let input = try ToolArguments.imageInput(from: parameters.arguments)
                    let languages = ToolArguments.strings("languages", in: parameters.arguments)
                    let result = try await service.extractText(input, languages: languages.isEmpty ? nil : languages)
                    return toolResult(result)
                case "ask_about_image":
                    let input = try ToolArguments.imageInput(from: parameters.arguments)
                    guard let question = ToolArguments.string("question", in: parameters.arguments) else {
                        throw SightloomError.missingQuestion
                    }
                    let result = try await service.askAboutImage(
                        input,
                        question: question,
                        detail: try ToolArguments.detail(from: parameters.arguments)
                    )
                    return toolResult(result)
                case "describe_ui":
                    let input = try ToolArguments.imageInput(from: parameters.arguments)
                    let result = try await service.describeUI(
                        input,
                        detail: try ToolArguments.detail(from: parameters.arguments),
                        focus: ToolArguments.string("focus", in: parameters.arguments)
                    )
                    return toolResult(result)
                case "describe_images":
                    let paths = ToolArguments.strings("paths", in: parameters.arguments).map(ImageInput.path)
                    let base64Images = ToolArguments.strings("base64_images", in: parameters.arguments).map(ImageInput.base64)
                    let inputs = paths + base64Images
                    guard !inputs.isEmpty else { throw SightloomError.missingImageInput }
                    let result = try await service.describeImages(
                        inputs,
                        detail: try ToolArguments.detail(from: parameters.arguments),
                        includeComparison: ToolArguments.bool("comparison", in: parameters.arguments) ?? false
                    )
                    return toolResult(result)
                case "check_availability":
                    let report = await service.availability()
                    return try CallTool.Result(
                        content: [text(MarkdownBridge.availabilityMarkdown(report))],
                        structuredContent: report,
                        isError: false
                    )
                case "clear_cache":
                    try await service.clearCache()
                    return .init(content: [text("Sightloom analysis cache cleared.")], isError: false)
                default:
                    throw MCPError.methodNotFound("Unknown Sightloom tool: \(parameters.name)")
                }
            } catch {
                return errorResult(error)
            }
        }
        return server
    }

    public static func runStdio(service: SightloomService) async throws {
        let server = await makeServer(service: service)
        Task { await service.prewarm() }
        try await server.start(transport: StdioTransport())
        await server.waitUntilCompleted()
    }

    private static func toolResult(_ result: SightloomToolResult) -> CallTool.Result {
        var structured: [String: Value] = [
            "cached": .bool(result.cached),
            "durationMilliseconds": .int(result.durationMilliseconds),
            "pageCount": .int(result.pageCount),
            "modelUsed": .bool(result.modelUsed),
            "warnings": .array(result.warnings.map { .string($0) })
        ]
        if let perception = result.perceptionMilliseconds { structured["perceptionMilliseconds"] = .int(perception) }
        if let language = result.languageMilliseconds { structured["languageMilliseconds"] = .int(language) }
        if let usage = result.languageUsage {
            structured["languageInputTokens"] = .int(usage.inputTokens)
            structured["languageCachedInputTokens"] = .int(usage.cachedInputTokens)
            structured["languageOutputTokens"] = .int(usage.outputTokens)
            structured["languageReasoningOutputTokens"] = .int(usage.reasoningOutputTokens)
        }
        return .init(
            content: [text(result.markdown)],
            structuredContent: .object(structured),
            isError: false
        )
    }

    private static func errorResult(_ error: Error) -> CallTool.Result {
        let message = error.localizedDescription
        let remediation: String
        if error is SightloomError {
            remediation = "\n\nIf this is an Apple Intelligence availability failure, run `check_availability` and use `extract_text` for OCR-only needs until the model is ready."
        } else if error is MCPError {
            remediation = ""
        } else {
            remediation = "\n\nUnexpected internal error. Check the Sightloom server logs/configuration and retry."
        }
        return .init(
            content: [text("Sightloom error: \(message)\(remediation)")],
            structuredContent: ["error": .string(message)],
            isError: true
        )
    }

    private static func text(_ value: String) -> Tool.Content {
        .text(text: value, annotations: nil, _meta: nil)
    }
}

enum MarkdownBridge {
    static func availabilityMarkdown(_ report: AvailabilityReport) -> String {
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
}
