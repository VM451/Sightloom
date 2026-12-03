import ArgumentParser
import SightloomCore

struct CheckAvailabilityCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "check-availability", abstract: "Check Apple Intelligence and vision capability.")

    @Flag(help: "Emit machine-readable JSON.")
    var json = false

    mutating func run() async throws {
        let report = try await CLISupport.service().availability()
        try CLISupport.emitAvailability(report, json: json)
    }
}

struct ClearCacheCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "clear-cache", abstract: "Clear Sightloom's result cache.")

    mutating func run() async throws {
        try await CLISupport.service().clearCache()
        print("Sightloom analysis cache cleared.")
    }
}

struct PrewarmCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "prewarm", abstract: "Warm the on-device language model.")

    mutating func run() async throws {
        let service = try CLISupport.service()
        await service.prewarmAndWait()
        print("Prewarm complete.")
    }
}
