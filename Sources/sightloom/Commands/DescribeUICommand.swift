import ArgumentParser
import SightloomCore

struct DescribeUICommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "describe-ui", abstract: "Analyze a UI screenshot, mockup, or error dialog.")

    @Argument(help: "Local image or PDF path.")
    var path: String

    @Option(help: "brief, standard, or detailed.")
    var detail: String?

    @Option(help: "Optional component, region, or defect focus.")
    var focus: String?

    @Flag(help: "Emit JSON metadata plus markdown.")
    var json = false

    mutating func run() async throws {
        let result = try await CLISupport.service().describeUI(
            .path(path),
            detail: try CLISupport.detail(detail),
            focus: focus
        )
        try CLISupport.emit(result, json: json)
    }
}
