import Foundation
import FoundationModels

@Generable(description: "A grounded visual description intended for a text-only coding agent.")
struct ImageDescriptionGeneration {
    @Guide(description: "One or two plain sentences naming the kind of image and its main subject.")
    var overview: String

    @Guide(description: "Up to 8 important visible objects, UI components, diagram nodes, or document regions. Write complete natural-language phrases with type, label when present, and approximate position; do not copy raw OCR lines or machine metadata.", .maximumCount(8))
    var elements: [String]

    @Guide(description: "Up to 6 concise synthesized visual style, color, layout, spacing, state, and composition observations that matter. Do not copy perception metadata verbatim.", .maximumCount(6))
    var visualDetails: [String]

    @Guide(description: "Up to 4 explicit uncertainties or missing details. Never fill gaps with guesses.", .maximumCount(4))
    var caveats: [String]

    @Guide(description: "Overall confidence: high, medium, or low.")
    var confidence: String
}

@Generable(description: "A grounded answer to a targeted question about an image.")
struct ImageAnswerGeneration {
    @Guide(description: "A direct answer in one to three sentences. Say unknown when the image does not contain enough evidence.")
    var answer: String

    @Guide(description: "Up to 5 short complete natural-language evidence items visible in the image or OCR facts. Never use bracketed placeholders or fragments.", .maximumCount(5))
    var evidence: [String]

    @Guide(description: "Overall confidence: high, medium, or low.")
    var confidence: String

    @Guide(description: "Up to 4 relevant uncertainties, ambiguity, or missing evidence.", .maximumCount(4))
    var caveats: [String]
}

@Generable(description: "A structured description of a software user interface screenshot or mockup.")
struct UIDescriptionGeneration {
    @Guide(description: "One or two sentences identifying the interface, platform if evident, and overall purpose.")
    var overview: String

    @Guide(description: "Up to 10 UI components in reading/layout order. Write complete phrases with labels, approximate positions, hierarchy, and visible state; never copy raw OCR lines verbatim.", .maximumCount(10))
    var components: [String]

    @Guide(description: "Up to 7 concise layout region, spacing, alignment, grouping, sizing, and visual hierarchy observations.", .maximumCount(7))
    var layout: [String]

    @Guide(description: "Up to 5 relevant synthesized color, typography, iconography, and style observations. Empty when uncertain.", .maximumCount(5))
    var style: [String]

    @Guide(description: "Up to 5 visible errors, warnings, disabled states, validation problems, or broken-layout clues. Empty when none are visible.", .maximumCount(5))
    var issues: [String]

    @Guide(description: "Explicit uncertainty or details that cannot be determined from pixels alone.")
    var caveats: [String]

    @Guide(description: "Overall confidence: high, medium, or low.")
    var confidence: String
}

@Generable(description: "A concise comparison of several images for a text-only coding agent.")
struct ImageComparisonGeneration {
    @Guide(description: "A concise comparison of the images, emphasizing meaningful similarities and differences.")
    var comparison: String

    @Guide(description: "Up to 8 specific complete natural-language differences with image numbers and positions where visible.", .maximumCount(8))
    var differences: [String]

    @Guide(description: "Explicit uncertainty or missing detail.")
    var caveats: [String]
}
