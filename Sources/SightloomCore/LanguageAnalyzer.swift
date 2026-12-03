import CoreGraphics
import Foundation
import FoundationModels

public actor LanguageAnalyzer {
    private enum SessionReuseKey: Hashable {
        case description
        case answer
        case ui
        case comparison
    }

    private var prewarmTask: Task<Void, Never>?
    private var reusableSessions: [SessionReuseKey: LanguageModelSession] = [:]
    private let includeImageAttachments: Bool

    public init(includeImageAttachments: Bool = true) {
        self.includeImageAttachments = includeImageAttachments
    }

    public func prewarm() {
        guard prewarmTask == nil else { return }
        prewarmTask = Task {
            await self.performPrewarm()
        }
    }

    public func prewarmAndWait() async {
        prewarm()
        await prewarmTask?.value
    }

    private func performPrewarm() async {
        guard SystemLanguageModel.default.isAvailable else { return }
        let session = reusableSession(
            for: .description,
            instructions: """
            You produce accurate, concise visual descriptions for a text-only software engineering agent.             Ground every claim in the attached image and supplied machine-perception facts.             Prefer the verbatim OCR facts only for the visible-text section and for validating labels. Use the attached image itself for objects, geometry, colors, layout, and state. Never invent text, controls, measurements, colors, or states. Do not copy machine-perception metadata verbatim into the output.             If uncertain, omit the claim or put it in caveats.
            """
        )
        defer { resetTranscript(of: session) }
        if includeImageAttachments, let image = WarmupImage.make() {
            _ = try? await session.respond(options: GenerationOptions(temperature: 0, maximumResponseTokens: 4)) {
                "Reply with the single word ready. Do not describe the attached warm-up image."
                Attachment(image)
            }
        } else {
            _ = try? await session.respond(
                to: "Reply with the single word ready.",
                options: GenerationOptions(temperature: 0, maximumResponseTokens: 4)
            )
        }
    }

    func availabilityReport(serverVersion: String) -> AvailabilityReport {
        let model = SystemLanguageModel.default
        let capabilities = model.capabilities
        var reason: String?
        var remediation: String?
        var status = "available"
        if case .unavailable(let unavailableReason) = model.availability {
            status = "unavailable"
            switch unavailableReason {
            case .deviceNotEligible:
                reason = "deviceNotEligible"
                remediation = "Use an Apple Silicon Mac that supports Apple Intelligence."
            case .appleIntelligenceNotEnabled:
                reason = "appleIntelligenceNotEnabled"
                remediation = "Enable Apple Intelligence in System Settings → Apple Intelligence, then retry."
            case .modelNotReady:
                reason = "modelNotReady"
                remediation = "Wait for the on-device model download/preparation to finish, then retry."
            @unknown default:
                reason = String(describing: unavailableReason)
                remediation = "Check Apple Intelligence settings and macOS updates."
            }
        } else if !capabilities.contains(.vision) {
            status = "visionUnavailable"
            reason = "missingVisionCapability"
            remediation = "Upgrade to macOS 27 or newer with an Apple Intelligence vision-capable system model."
        }
        return AvailabilityReport(
            status: status,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            systemModelAvailable: model.isAvailable,
            visionCapability: capabilities.contains(.vision),
            guidedGenerationCapability: capabilities.contains(.guidedGeneration),
            contextSize: model.contextSize,
            reason: reason,
            remediation: remediation,
            serverVersion: serverVersion
        )
    }

    func describeImage(
        pages: [AnalyzedPage],
        detail: DetailLevel,
        focus: String?
    ) async throws -> (generation: ImageDescriptionGeneration, usage: LanguageUsageMetrics) {
        try ensureVisionReady()
        let session = reusableSession(for: .description, instructions: """
            You produce accurate, concise visual descriptions for a text-only software engineering agent. \
            Ground every claim in the attached image and supplied machine-perception facts. \
            Prefer the verbatim OCR facts only for the visible-text section and for validating labels. Use the attached image itself for objects, geometry, colors, layout, and state. Never invent text, controls, measurements, colors, or states. Do not copy machine-perception metadata verbatim into the output. \
            If uncertain, omit the claim or put it in caveats.
            """)
        defer { resetTranscript(of: session) }
        let facts = factsSummary(for: pages, detail: detail)
        let attachments = attachments(for: pages)
        let focusText = focus?.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let response = try await session.respond(
                generating: ImageDescriptionGeneration.self,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: detail.maximumResponseTokens)
            ) {
                "Analyze the attached image at \(detail.rawValue) detail for a coding agent."
                if let focusText, !focusText.isEmpty {
                    "Focus especially on: \(focusText)"
                }
                "Machine-perception facts extracted on-device:\n\(facts)"
                if pages.count > attachments.count {
                    "The input has \(pages.count) pages; only the first \(attachments.count) pages are attached visually, but facts for all pages are included above."
                }
                for attachment in attachments {
                    attachment
                }
            }
            return (response.content, usageMetrics(response.usage))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SightloomError.generationFailed(error.localizedDescription)
        }
    }

    func answerQuestion(
        question: String,
        pages: [AnalyzedPage],
        detail: DetailLevel
    ) async throws -> (generation: ImageAnswerGeneration, usage: LanguageUsageMetrics) {
        try ensureVisionReady()
        let session = reusableSession(for: .answer, instructions: """
            You answer targeted questions about images for a text-only software engineering agent. \
            Answer only from visible evidence and machine-perception facts. Evidence entries must be complete natural-language observations, never bracketed placeholders. \
            If the evidence is insufficient, say that plainly instead of guessing.
            """)
        defer { resetTranscript(of: session) }
        let facts = factsSummary(for: pages, detail: detail)
        let attachments = attachments(for: pages)
        do {
            let response = try await session.respond(
                generating: ImageAnswerGeneration.self,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: min(420, detail.maximumResponseTokens))
            ) {
                "Question: \(question)"
                "Answer the question directly, then list only evidence that supports it. Do not redescribe unrelated parts of the image."
                "Machine-perception facts extracted on-device:\n\(facts)"
                if pages.count > attachments.count {
                    "The input has \(pages.count) pages; only the first \(attachments.count) pages are attached visually, but facts for all pages are included above."
                }
                for attachment in attachments {
                    attachment
                }
            }
            return (response.content, usageMetrics(response.usage))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SightloomError.generationFailed(error.localizedDescription)
        }
    }

    func describeUI(
        pages: [AnalyzedPage],
        detail: DetailLevel,
        focus: String?
    ) async throws -> (generation: UIDescriptionGeneration, usage: LanguageUsageMetrics) {
        try ensureVisionReady()
        let session = reusableSession(for: .ui, instructions: """
            You analyze software UI screenshots, mockups, and error dialogs for a text-only coding agent. \
            Identify component hierarchy, labels, layout, visual state, and visible defects. \
            Use OCR facts verbatim for text, but use the attached image itself for hierarchy, geometry, colors, spacing, and states. Do not infer implementation details that pixels cannot prove.
            """)
        defer { resetTranscript(of: session) }
        let facts = factsSummary(for: pages, detail: detail)
        let attachments = attachments(for: pages)
        let focusText = focus?.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let response = try await session.respond(
                generating: UIDescriptionGeneration.self,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: detail.maximumResponseTokens)
            ) {
                "Analyze this user interface at \(detail.rawValue) detail. Prioritize actionable layout, component, state, spacing, and error information."
                if let focusText, !focusText.isEmpty {
                    "Focus especially on: \(focusText)"
                }
                "Machine-perception facts extracted on-device:\n\(facts)"
                if pages.count > attachments.count {
                    "The input has \(pages.count) pages; only the first \(attachments.count) pages are attached visually, but facts for all pages are included above."
                }
                for attachment in attachments {
                    attachment
                }
            }
            return (response.content, usageMetrics(response.usage))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SightloomError.generationFailed(error.localizedDescription)
        }
    }

    func compareImages(
        inputs: [(label: String, image: CGImage)],
        facts: String,
        detail: DetailLevel
    ) async throws -> (generation: ImageComparisonGeneration, usage: LanguageUsageMetrics) {
        try ensureVisionReady()
        let session = reusableSession(for: .comparison, instructions: """
            You compare images for a text-only software engineering agent. \
            Report only meaningful visible similarities and differences, with image labels. Never speculate beyond the evidence.
            """)
        defer { resetTranscript(of: session) }
        let attachments = inputs.prefix(4).map { Attachment($0.image).label($0.label) }
        do {
            let response = try await session.respond(
                generating: ImageComparisonGeneration.self,
                options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: detail.maximumResponseTokens)
            ) {
                "Compare the attached labeled images. Focus on meaningful visual, textual, layout, state, and content differences."
                "Machine-perception facts extracted on-device:\n\(facts)"
                if inputs.count > attachments.count {
                    "Only the first \(attachments.count) images are attached visually; facts for all inputs are included above."
                }
                for attachment in attachments {
                    attachment
                }
            }
            return (response.content, usageMetrics(response.usage))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SightloomError.generationFailed(error.localizedDescription)
        }
    }


    private func reusableSession(for key: SessionReuseKey, instructions: String) -> LanguageModelSession {
        if let session = reusableSessions[key] {
            return session
        }
        let session = LanguageModelSession(instructions: instructions)
        reusableSessions[key] = session
        return session
    }

    private func resetTranscript(of session: LanguageModelSession) {
        let instructionEntries = session.transcript.filter { entry in
            if case .instructions = entry { return true }
            return false
        }
        session.transcript = Transcript(entries: instructionEntries)
    }

    private func usageMetrics(_ usage: LanguageModelSession.Usage) -> LanguageUsageMetrics {
        LanguageUsageMetrics(
            inputTokens: usage.input.totalTokenCount,
            cachedInputTokens: usage.input.cachedTokenCount,
            outputTokens: usage.output.totalTokenCount,
            reasoningOutputTokens: usage.output.reasoningTokenCount
        )
    }

    private func ensureVisionReady() throws {
        let model = SystemLanguageModel.default
        guard model.isAvailable else {
            let report = availabilityReport(serverVersion: "unknown")
            throw SightloomError.modelUnavailable(report.reason ?? "unknown")
        }
        guard model.capabilities.contains(.vision) else {
            throw SightloomError.visionCapabilityUnavailable
        }
    }

    private func factsSummary(for pages: [AnalyzedPage], detail: DetailLevel) -> String {
        let blockLimit: Int
        switch detail {
        case .brief: blockLimit = 15
        case .standard: blockLimit = 35
        case .detailed: blockLimit = 70
        }
        return pages.map { analyzed in
            "Page \(analyzed.page.pageNumber):\n" + analyzed.perception.compactSummary(maximumTextBlocks: blockLimit)
        }.joined(separator: "\n---\n")
    }

    private func attachments(for pages: [AnalyzedPage]) -> [Attachment<ImageAttachmentContent>] {
        guard includeImageAttachments else { return [] }
        return pages.prefix(4).map {
            Attachment($0.page.cgImage).label("page \($0.page.pageNumber)")
        }
    }
}
