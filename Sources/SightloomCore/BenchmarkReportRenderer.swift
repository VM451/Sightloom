import Foundation

public enum BenchmarkReportRenderer {
    public static func markdown(_ report: BenchmarkReport) -> String {
        let summary = report.summary
        var lines = [
            "# Sightloom benchmark report",
            "",
            "- Manifest: `\(report.manifestPath)`",
            "- Detail: `\(report.detail.rawValue)`",
            "- Cases: \(summary.completedCases)/\(summary.totalCases) completed, \(summary.errorCases) errors",
            "- Generation: \(report.includeGeneration ? "enabled" : "disabled")",
            "- Questions: \(report.includeQuestions ? "enabled" : "disabled")",
            ""
        ]
        if let value = summary.meanOCRCharacterAccuracy {
            lines.append("- Mean OCR character accuracy: \(percent(value))")
        }
        if let value = summary.meanDescriptionFactCoverage {
            lines.append("- Mean reference-fact coverage: \(percent(value))")
        }
        if let value = summary.meanQuestionAccuracy {
            lines.append("- Mean question accuracy: \(percent(value))")
        }
        if let value = summary.hallucinationRate {
            lines.append("- Forbidden-claim hallucination rate: \(percent(value))")
        }
        if let value = summary.medianOCRLatencyMilliseconds {
            lines.append("- Median OCR latency: \(value) ms")
        }
        if let value = summary.medianDescriptionLatencyMilliseconds {
            lines.append("- Median description latency: \(value) ms")
        }
        if let value = summary.p95DescriptionLatencyMilliseconds {
            lines.append("- 95th percentile description latency: \(value) ms")
        }
        if let value = summary.medianQuestionLatencyMilliseconds {
            lines.append("- Median question latency: \(value) ms")
        }
        if let value = summary.p95QuestionLatencyMilliseconds {
            lines.append("- 95th percentile question latency: \(value) ms")
        }
        lines.append("")
        lines.append("## Case results")
        lines.append("")
        lines.append("| Case | Category | OCR | Facts | Questions | Hallucination hits | Error |")
        lines.append("| --- | --- | ---: | ---: | ---: | --- | --- |")
        for result in report.caseResults {
            lines.append(
                "| \(result.id) | \(result.category) | \(result.ocrCharacterAccuracy.map(percent) ?? "—") | \(result.descriptionFactCoverage.map(percent) ?? "—") | \(result.questionAccuracy.map(percent) ?? "—") | \(result.forbiddenClaimHits.count) | \(result.error ?? "") |"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }
}
