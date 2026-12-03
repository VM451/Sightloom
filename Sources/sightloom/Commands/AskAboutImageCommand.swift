import ArgumentParser
import SightloomCore

struct AskAboutImageCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "ask-about-image", abstract: "Answer a targeted question about an image.")

    @Argument(help: "Local image or PDF path.")
    var path: String

    @Argument(help: "Question to answer.")
    var question: String

    @Option(help: "brief, standard, or detailed.")
    var detail: String?

    @Flag(help: "Emit JSON metadata plus markdown.")
    var json = false

    mutating func run() async throws {
        let result = try await CLISupport.service().askAboutImage(
            .path(path),
            question: question,
            detail: try CLISupport.detail(detail)
        )
        try CLISupport.emit(result, json: json)
    }
}
