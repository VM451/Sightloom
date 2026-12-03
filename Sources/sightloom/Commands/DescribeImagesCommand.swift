import ArgumentParser
import SightloomCore

struct DescribeImagesCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "describe-images", abstract: "Analyze a batch of image paths.")

    @Argument(help: "Two or more local image/PDF paths.")
    var paths: [String]

    @Option(help: "brief, standard, or detailed.")
    var detail: String?

    @Flag(help: "Include a cross-image comparison.")
    var comparison = false

    @Flag(help: "Emit JSON metadata plus markdown.")
    var json = false

    mutating func run() async throws {
        let result = try await CLISupport.service().describeImages(
            paths.map(ImageInput.path),
            detail: try CLISupport.detail(detail),
            includeComparison: comparison
        )
        try CLISupport.emit(result, json: json)
    }
}
