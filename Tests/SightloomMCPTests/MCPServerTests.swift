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
    let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/ui-settings.png")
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

private func extractText(_ content: Tool.Content) -> String? {
    guard case .text(let text, _, _) = content else { return nil }
    return text
}

private struct MCPTestHarness {
    var client: Client
    var server: Server

    init() async throws {
        let configuration = SightloomConfiguration(
            ocrLanguages: ["en-US"],
            cacheEnabled: false,
            cacheDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        )
        let service = SightloomService(configuration: configuration)
        server = await SightloomMCPServer.makeServer(service: service)
        let pair = await InMemoryTransport.createConnectedPair()
        try await server.start(transport: pair.server)
        client = Client(name: "sightloom-tests", version: "1.0.0")
        _ = try await client.connect(transport: pair.client)
    }

    func finish() async {
        await client.disconnect()
        await server.stop()
    }
}
