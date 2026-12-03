import ArgumentParser
import SightloomCore

struct DescribeImageCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "describe-image", abstract: "Describe one image using on-device analysis.")

    @Argument(help: "Local PNG, JPEG, HEIC, WebP, GIF, TIFF, or PDF path.")
    var path: String

    @Option(help: "brief, standard, or detailed.")
    var detail: String?

    @Option(help: "Optional visual focus.")
    var focus: String?

    @Flag(help: "Emit JSON metadata plus markdown.")
    var json = false

    mutating func run() async throws {
        let result = try await CLISupport.service().describeImage(
            .path(path),
            detail: try CLISupport.detail(detail),
            focus: focus
        )
        try CLISupport.emit(result, json: json)
    }
}
