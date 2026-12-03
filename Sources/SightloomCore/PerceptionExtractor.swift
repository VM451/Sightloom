import CoreGraphics
import Foundation
import Vision

public struct PerceptionExtractor: Sendable {
    public var ocrLanguages: [String]

    public init(ocrLanguages: [String] = []) {
        self.ocrLanguages = ocrLanguages
    }

    public func analyze(image: CGImage) async -> PerceptionReport {
        async let textBlocks = safeTextBlocks(image: image)
        async let classifications = safeClassifications(image: image)
        async let rectangles = safeRectangles(image: image)
        async let barcodes = safeBarcodes(image: image)
        async let faces = safeFaces(image: image)
        async let salient = safeSalientRegions(image: image)

        let colors = DominantColorExtractor.extract(from: image)
        return await PerceptionReport(
            imageWidth: image.width,
            imageHeight: image.height,
            textBlocks: textBlocks,
            classifications: classifications,
            rectangles: rectangles,
            barcodes: barcodes,
            faceCount: faces.count,
            faceRegions: faces,
            salientRegions: salient,
            dominantColors: colors,
            warnings: []
        )
    }

    public func extractTextBlocks(image: CGImage, languages overrideLanguages: [String]? = nil) async throws -> [TextBlock] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let effectiveLanguages = overrideLanguages ?? ocrLanguages
        request.automaticallyDetectsLanguage = effectiveLanguages.isEmpty
        request.recognitionLanguages = effectiveLanguages.map { Locale.Language(identifier: $0) }
        let observations = try await request.perform(on: image)
        let blocks = observations.enumerated().map { _, observation -> TextBlock in
            let transcript = observation.transcript.isEmpty
                ? (observation.topCandidates(1).first?.string ?? "")
                : observation.transcript
            let bounds = Self.quadrilateralBounds(
                topLeft: observation.topLeft,
                topRight: observation.topRight,
                bottomRight: observation.bottomRight,
                bottomLeft: observation.bottomLeft
            )
            return TextBlock(
                text: transcript,
                confidence: Double(observation.confidence),
                bounds: bounds,
                region: bounds.regionName,
                readingOrder: 0,
                isTitle: observation.isTitle
            )
        }
        .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .sorted {
            if abs($0.bounds.y - $1.bounds.y) > 0.025 { return $0.bounds.y > $1.bounds.y }
            return $0.bounds.x < $1.bounds.x
        }
        return blocks.enumerated().map { index, block in
            var copy = block
            copy.readingOrder = index + 1
            return copy
        }
    }

    private func safeTextBlocks(image: CGImage) async -> [TextBlock] {
        (try? await extractTextBlocks(image: image)) ?? []
    }

    private func safeClassifications(image: CGImage) async -> [ClassificationFact] {
        guard let observations = try? await ClassifyImageRequest().perform(on: image) else { return [] }
        return observations
            .filter { $0.confidence > 0.08 }
            .sorted { $0.confidence > $1.confidence }
            .prefix(8)
            .map { ClassificationFact(identifier: $0.identifier.replacingOccurrences(of: "_", with: " "), confidence: Double($0.confidence)) }
    }

    private func safeRectangles(image: CGImage) async -> [RegionFact] {
        var request = DetectRectanglesRequest()
        request.minimumConfidence = 0.25
        request.minimumSize = 0.03
        request.maximumObservations = 20
        guard let observations = try? await request.perform(on: image) else { return [] }
        return observations.prefix(12).map {
            let bounds = Self.quadrilateralBounds(topLeft: $0.topLeft, topRight: $0.topRight, bottomRight: $0.bottomRight, bottomLeft: $0.bottomLeft)
            return RegionFact(bounds: bounds, region: bounds.regionName, confidence: Double($0.confidence))
        }
    }

    private func safeBarcodes(image: CGImage) async -> [BarcodeFact] {
        guard let observations = try? await DetectBarcodesRequest().perform(on: image) else { return [] }
        return observations.prefix(8).map {
            let bounds = Self.quadrilateralBounds(topLeft: $0.topLeft, topRight: $0.topRight, bottomRight: $0.bottomRight, bottomLeft: $0.bottomLeft)
            return BarcodeFact(symbology: String(describing: $0.symbology), payload: $0.payloadString, region: bounds.regionName)
        }
    }

    private func safeFaces(image: CGImage) async -> [RegionFact] {
        guard let observations = try? await DetectFaceRectanglesRequest().perform(on: image) else { return [] }
        return observations.prefix(10).map {
            let rect = $0.boundingBox.cgRect
            let bounds = NormalizedBounds(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height)
            return RegionFact(bounds: bounds, region: bounds.regionName, confidence: Double($0.confidence))
        }
    }

    private func safeSalientRegions(image: CGImage) async -> [RegionFact] {
        guard let observation = try? await GenerateObjectnessBasedSaliencyImageRequest().perform(on: image) else { return [] }
        return observation.salientObjects.prefix(6).map {
            let bounds = Self.quadrilateralBounds(topLeft: $0.topLeft, topRight: $0.topRight, bottomRight: $0.bottomRight, bottomLeft: $0.bottomLeft)
            return RegionFact(bounds: bounds, region: bounds.regionName, confidence: Double($0.confidence))
        }
    }



    private static func quadrilateralBounds(
        topLeft: NormalizedPoint,
        topRight: NormalizedPoint,
        bottomRight: NormalizedPoint,
        bottomLeft: NormalizedPoint
    ) -> NormalizedBounds {
        let xs = [topLeft.x, topRight.x, bottomRight.x, bottomLeft.x]
        let ys = [topLeft.y, topRight.y, bottomRight.y, bottomLeft.y]
        let minX = xs.min() ?? 0
        let maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0
        let maxY = ys.max() ?? 0
        return NormalizedBounds(
            x: max(0, minX),
            y: max(0, minY),
            width: min(1, maxX - minX),
            height: min(1, maxY - minY)
        )
    }
}
