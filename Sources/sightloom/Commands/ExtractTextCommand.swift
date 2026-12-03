import ArgumentParser
import SightloomCore

struct ExtractTextCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "extract-text", abstract: "Extract visible text using OCR only.")

    @Argument(help: "Local image or PDF path.")
    var path: String

    @Option(help: "OCR language code. Repeat for multiple languages.")
    var languages: [String] = []

    @Flag(help: "Emit JSON metadata plus markdown.")
    var json = false

    mutating func run() async throws {
        let result = try await CLISupport.service().extractText(.path(path), languages: languages.isEmpty ? nil : languages)
        try CLISupport.emit(result, json: json)
    }
}
