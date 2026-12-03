import ArgumentParser
import Foundation
import SightloomCore

struct BenchmarkCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "benchmark", abstract: "Run the Sightloom benchmark corpus and write JSON/Markdown reports.")

    @Option(help: "Benchmark manifest path.")
    var manifest: String = "Benchmarks/Corpus/benchmark.json"

    @Option(help: "JSON report output path.")
    var output: String = "Benchmarks/Results/latest.json"

    @Option(help: "Maximum number of cases to run.")
    var limit: Int?

    @Option(help: "Run only one category.")
    var category: String?

    @Option(help: "brief, standard, or detailed.")
    var detail: String = "standard"

    @Flag(help: "Measure OCR only; skip generation and questions.")
    var ocrOnly = false

    @Flag(help: "Generate descriptions but skip per-question visual question answering.")
    var skipQuestions = false

    @Flag(help: "Allow reuse of the result cache. Disabled by default so latency measurements are uncached.")
    var useCache = false

    mutating func run() async throws {
        guard let detailLevel = DetailLevel(rawValue: detail) else {
            throw ValidationError("detail must be one of: brief, standard, detailed")
        }
        var configuration = try SightloomConfiguration.load()
        configuration.cacheEnabled = useCache
        let service = SightloomService(configuration: configuration)

        let manifestURL = URL(fileURLWithPath: (manifest as NSString).expandingTildeInPath)
        let outputURL = URL(fileURLWithPath: (output as NSString).expandingTildeInPath)
        let runner = BenchmarkRunner(service: service)
        let manifest = try runner.loadManifest(at: manifestURL)
        var selected = manifest.cases
        if let category {
            selected = selected.filter { $0.category == category }
        }
        if let limit {
            selected = Array(selected.prefix(max(0, limit)))
        }

        let options = BenchmarkOptions(
            limit: limit,
            category: category,
            detail: detailLevel,
            includeGeneration: !ocrOnly,
            includeQuestions: !ocrOnly && !skipQuestions
        )
        var results: [BenchmarkCaseResult] = []
        results.reserveCapacity(selected.count)
        let baseURL = manifestURL.deletingLastPathComponent()
        for (index, benchmarkCase) in selected.enumerated() {
            FileHandle.standardOutput.write(Data("[\(index + 1)/\(selected.count)] \(benchmarkCase.id)\n".utf8))
            let result = await runner.runCase(
                benchmarkCase,
                imagePath: baseURL.appendingPathComponent(benchmarkCase.path).path,
                options: options
            )
            results.append(result)
        }
        let report = BenchmarkReport(
            manifestPath: manifestURL.path,
            detail: detailLevel,
            includeGeneration: options.includeGeneration,
            includeQuestions: options.includeQuestions,
            caseResults: results,
            summary: runner.summarize(results, totalCases: selected.count)
        )

        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: outputURL, options: .atomic)
        let markdown = BenchmarkReportRenderer.markdown(report)
        try markdown.write(to: outputURL.deletingPathExtension().appendingPathExtension("md"), atomically: true, encoding: .utf8)
        print(markdown)
        print("JSON report: \(outputURL.path)")
    }
}
