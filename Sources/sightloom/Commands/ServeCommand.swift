import ArgumentParser
import SightloomCore
import SightloomMCP

struct ServeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serve",
        abstract: "Run the Sightloom MCP server over stdio. This is the default command."
    )

    mutating func run() async throws {
        try await SightloomMCPServer.runStdio(service: CLISupport.service())
    }
}
