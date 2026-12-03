import Foundation
import MCP
import Testing
@testable import SightloomCore
@testable import SightloomMCP

@Test func serverListsAllSightloomTools() async throws {
    let harness = try await MCPTestHarness()
    let (tools, _) = try await harness.client.listTools()
    #expect(tools.map(\.name) == [
        "describe_image",
        "extract_text",
        "ask_about_image",
        "describe_ui",
        "describe_images",
        "check_availability",
        "clear_cache"
    ])
    #expect(tools.allSatisfy { $0.annotations.readOnlyHint == true || $0.name == "clear_cache" })
    await harness.finish()
}

@Test func toolSchemasAreStrictAndAnnotatedCorrectly() async throws {
    let harness = try await MCPTestHarness()
    let (tools, _) = try await harness.client.listTools()
    for tool in tools {
        let schema = tool.inputSchema.objectValue
        #expect(schema?["type"]?.stringValue == "object", "\(tool.name) schema must be an object")
        #expect(schema?["additionalProperties"]?.boolValue == false, "\(tool.name) must reject unknown arguments")
        #expect(tool.annotations.openWorldHint == false, "\(tool.name) must not be open-world")
    }

    let askTool = try #require(tools.first { $0.name == "ask_about_image" })
    let required = askTool.inputSchema.objectValue?["required"]?.arrayValue?.compactMap(\.stringValue)
    #expect(required == ["question"])

    let clearTool = try #require(tools.first { $0.name == "clear_cache" })
    #expect(clearTool.annotations.destructiveHint == true)
    #expect(clearTool.annotations.idempotentHint == true)
    await harness.finish()
}

@Test func checkAvailabilityRoundTrip() async throws {
    let harness = try await MCPTestHarness()
    let response = try await harness.client.callTool(name: "check_availability", arguments: [:])
    #expect(response.isError == false)
    let text = response.content.compactMap(extractText).joined(separator: "\n")
    #expect(text.contains("Sightloom availability"))
    #expect(text.contains("Vision capability"))
    await harness.finish()
}

@Test func invalidImageInputReturnsToolErrorNotProtocolCrash() async throws {
    let harness = try await MCPTestHarness()
    let response = try await harness.client.callTool(name: "extract_text", arguments: ["path": "/definitely/not/a/real/image.png"])
    #expect(response.isError == true)
    let text = response.content.compactMap(extractText).joined(separator: "\n")
    #expect(text.contains("Sightloom error"))
    await harness.finish()
}

@Test func extractTextRoundTripThroughMCP() async throws {
    let harness = try await MCPTestHarness()
    let fixture = fixtureURL("ui-settings.png")
    let response = try await harness.client.callTool(name: "extract_text", arguments: [
        "path": .string(fixture.path),
        "languages": .array([.string("en-US")])
    ])
    #expect(response.isError == false)
    let text = response.content.compactMap(extractText).joined(separator: "\n")
    #expect(text.contains("Settings"))
    #expect(text.contains("Allow Notifications"))
    await harness.finish()
}

@Test func extractTextAcceptsBase64AndDataURL() async throws {
    let harness = try await MCPTestHarness()
    let bytes = try Data(contentsOf: fixtureURL("ui-settings.png"))

    let raw = try await harness.client.callTool(name: "extract_text", arguments: [
        "base64": .string(bytes.base64EncodedString()),
        "languages": .array([.string("en-US")])
    ])
    #expect(raw.isError == false)
    #expect(raw.content.compactMap(extractText).joined(separator: "\n").contains("Allow Notifications"))

    let dataURL = try await harness.client.callTool(name: "extract_text", arguments: [
        "base64": .string("data:image/png;base64,\(bytes.base64EncodedString())"),
        "languages": .array([.string("en-US")])
    ])
    #expect(dataURL.isError == false)
    #expect(dataURL.content.compactMap(extractText).joined(separator: "\n").contains("Allow Notifications"))
    await harness.finish()
}

@Test func extractTextCacheLifecycleThroughMCP() async throws {
    let harness = try await MCPTestHarness(cacheEnabled: true)
    let bytes = try Data(contentsOf: fixtureURL("ui-settings.png"))
    let arguments: [String: Value] = [
        "base64": .string(bytes.base64EncodedString()),
        "languages": .array([.string("en-US")])
    ]

    let first = try await harness.callToolWithStructuredContent(name: "extract_text", arguments: arguments)
    #expect(first.structuredContent?.objectValue?["cached"]?.boolValue == false)

    let second = try await harness.callToolWithStructuredContent(name: "extract_text", arguments: arguments)
    #expect(second.structuredContent?.objectValue?["cached"]?.boolValue == true)

    let cleared = try await harness.client.callTool(name: "clear_cache", arguments: [:])
    #expect(cleared.isError == false)

    let third = try await harness.callToolWithStructuredContent(name: "extract_text", arguments: arguments)
    #expect(third.structuredContent?.objectValue?["cached"]?.boolValue == false)
    await harness.finish()
}

@Test func askAboutImageRejectsMissingOrBlankQuestion() async throws {
    let harness = try await MCPTestHarness()
    let base64 = try Data(contentsOf: fixtureURL("ui-settings.png")).base64EncodedString()

    let missing = try await harness.client.callTool(name: "ask_about_image", arguments: ["base64": .string(base64)])
    #expect(missing.isError == true)
    #expect(missing.content.compactMap(extractText).joined(separator: "\n").contains("question"))

    let blank = try await harness.client.callTool(name: "ask_about_image", arguments: [
        "base64": .string(base64),
        "question": .string("   ")
    ])
    #expect(blank.isError == true)
    #expect(blank.content.compactMap(extractText).joined(separator: "\n").contains("Sightloom error"))
    await harness.finish()
}

@Test func describeImageRejectsConflictingMissingAndInvalidInputs() async throws {
    let harness = try await MCPTestHarness()
    let base64 = try Data(contentsOf: fixtureURL("ui-settings.png")).base64EncodedString()

    let conflicting = try await harness.client.callTool(name: "describe_image", arguments: [
        "path": .string(fixtureURL("ui-settings.png").path),
        "base64": .string(base64)
    ])
    #expect(conflicting.isError == true)

    let missing = try await harness.client.callTool(name: "describe_image", arguments: [:])
    #expect(missing.isError == true)

    let invalidDetail = try await harness.client.callTool(name: "describe_image", arguments: [
        "base64": .string(base64),
        "detail": .string("exhaustive")
    ])
    #expect(invalidDetail.isError == true)
    #expect(invalidDetail.content.compactMap(extractText).joined(separator: "\n").contains("detail"))
    await harness.finish()
}

@Test func describeImagesRejectsEmptyAndOversizedBatches() async throws {
    let harness = try await MCPTestHarness()
    let base64 = try Data(contentsOf: fixtureURL("ui-settings.png")).base64EncodedString()

    let empty = try await harness.client.callTool(name: "describe_images", arguments: [:])
    #expect(empty.isError == true)

    let oversized = try await harness.client.callTool(name: "describe_images", arguments: [
        "base64_images": .array(Array(repeating: .string(base64), count: 9))
    ])
    #expect(oversized.isError == true)
    #expect(oversized.content.compactMap(extractText).joined(separator: "\n").contains("Too many images"))
    await harness.finish()
}

@Test func unknownToolReturnsErrorAndServerStaysHealthy() async throws {
    let harness = try await MCPTestHarness()
    let unknown = try await harness.client.callTool(name: "not_a_real_tool", arguments: [:])
    #expect(unknown.isError == true)

    let followUp = try await harness.client.callTool(name: "check_availability", arguments: [:])
    #expect(followUp.isError == false)
    await harness.finish()
}

@Test func clearCacheSucceeds() async throws {
    let harness = try await MCPTestHarness()
    let response = try await harness.client.callTool(name: "clear_cache", arguments: [:])
    #expect(response.isError == false)
    await harness.finish()
}

private func fixtureURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/\(name)")
}

private func extractText(_ content: Tool.Content) -> String? {
    guard case .text(let text, _, _) = content else { return nil }
    return text
}

private struct MCPTestHarness {
    var client: Client
    var server: Server

    init(cacheEnabled: Bool = false) async throws {
        let configuration = SightloomConfiguration(
            ocrLanguages: ["en-US"],
            cacheEnabled: cacheEnabled,
            cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        )
        let service = SightloomService(configuration: configuration)
        server = await SightloomMCPServer.makeServer(service: service)
        let pair = await InMemoryTransport.createConnectedPair()
        try await server.start(transport: pair.server)
        client = Client(name: "sightloom-tests", version: "1.0.0")
        _ = try await client.connect(transport: pair.client)
    }

    func callToolWithStructuredContent(name: String, arguments: [String: Value]) async throws -> CallTool.Result {
        try await client.send(CallTool.request(.init(name: name, arguments: arguments))).value
    }

    func finish() async {
        await client.disconnect()
        await server.stop()
    }
}
