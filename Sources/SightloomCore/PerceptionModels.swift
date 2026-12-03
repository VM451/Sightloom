import CoreGraphics
import Foundation

public struct NormalizedBounds: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var centerX: Double { x + width / 2 }
    public var centerY: Double { y + height / 2 }

    public var regionName: String {
        let vertical: String
        if centerY >= 2.0 / 3.0 { vertical = "top" }
        else if centerY <= 1.0 / 3.0 { vertical = "bottom" }
        else { vertical = "middle" }
        let horizontal: String
        if centerX <= 1.0 / 3.0 { horizontal = "left" }
        else if centerX >= 2.0 / 3.0 { horizontal = "right" }
        else { horizontal = "center" }
        if vertical == "middle" && horizontal == "center" { return "center" }
        if vertical == "middle" { return "middle-\(horizontal)" }
        if horizontal == "center" { return "\(vertical)-center" }
        return "\(vertical)-\(horizontal)"
    }
}

public struct TextBlock: Codable, Sendable, Equatable {
    public var text: String
    public var confidence: Double
    public var bounds: NormalizedBounds
    public var region: String
    public var readingOrder: Int
    public var isTitle: Bool
}

public struct ClassificationFact: Codable, Sendable, Equatable {
    public var identifier: String
    public var confidence: Double
}

public struct RegionFact: Codable, Sendable, Equatable {
    public var bounds: NormalizedBounds
    public var region: String
    public var confidence: Double
}

public struct BarcodeFact: Codable, Sendable, Equatable {
    public var symbology: String
    public var payload: String?
    public var region: String
}

public struct ColorFact: Codable, Sendable, Equatable {
    public var hex: String
    public var proportion: Double
    public var approximateName: String
}

public struct PerceptionReport: Codable, Sendable, Equatable {
    public var imageWidth: Int
    public var imageHeight: Int
    public var textBlocks: [TextBlock]
    public var classifications: [ClassificationFact]
    public var rectangles: [RegionFact]
    public var barcodes: [BarcodeFact]
    public var faceCount: Int
    public var faceRegions: [RegionFact]
    public var salientRegions: [RegionFact]
    public var dominantColors: [ColorFact]
    public var warnings: [String]

    public var visibleTextLines: [String] {
        textBlocks.sorted { $0.readingOrder < $1.readingOrder }.map(\.text)
    }

    public func compactSummary(maximumTextBlocks: Int) -> String {
        var lines: [String] = []
        lines.append("Image size: \(imageWidth)x\(imageHeight) pixels")
        if !textBlocks.isEmpty {
            lines.append("OCR text in reading order:")
            for block in textBlocks.prefix(maximumTextBlocks) {
                lines.append("- [\(block.region)] \(block.text) (confidence \(String(format: "%.2f", block.confidence)))")
            }
            if textBlocks.count > maximumTextBlocks {
                lines.append("- … \(textBlocks.count - maximumTextBlocks) additional OCR blocks omitted")
            }
        } else {
            lines.append("OCR text: none detected")
        }
        if !classifications.isEmpty {
            lines.append("Classifications: " + classifications.prefix(6).map { "\($0.identifier) \(String(format: "%.2f", $0.confidence))" }.joined(separator: ", "))
        }
        if !rectangles.isEmpty {
            lines.append("Detected rectangular regions: \(rectangles.count), prominent at " + rectangles.prefix(5).map(\.region).joined(separator: ", "))
        }
        if faceCount > 0 { lines.append("Faces detected: \(faceCount)") }
        if !barcodes.isEmpty {
            lines.append("Barcodes: " + barcodes.map { "\($0.symbology) \(($0.payload ?? "payload unavailable"))" }.joined(separator: "; "))
        }
        if !salientRegions.isEmpty {
            lines.append("Salient regions: " + salientRegions.prefix(5).map(\.region).joined(separator: ", "))
        }
        if !dominantColors.isEmpty {
            lines.append("Dominant colors: " + dominantColors.prefix(5).map { "\($0.approximateName) \($0.hex) \(Int(($0.proportion * 100).rounded()))%" }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}

public struct AnalyzedPage: @unchecked Sendable {
    public var page: ImagePage
    public var perception: PerceptionReport

    public init(page: ImagePage, perception: PerceptionReport) {
        self.page = page
        self.perception = perception
    }
}
