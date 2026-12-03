import Foundation
import MCP
import SightloomCore

enum SightloomToolCatalog {
    static let all: [Tool] = [
        describeImage,
        extractText,
        askAboutImage,
        describeUI,
        describeImages,
        checkAvailability,
        clearCache
    ]

    static let describeImage = Tool(
        name: "describe_image",
        description: "Analyze an image fully on this Mac and return a structured text description for a model that cannot inspect pixels. Use automatically for screenshots, mockups, diagrams, photos, scans, or image attachments. Local file paths are preferred; base64/data URLs are supported when no file exists.",
        inputSchema: schema(properties: imageProperties(extra: [
            "detail": detailSchema,
            "focus": ["type": "string", "description": "Optional area, element, or concern to prioritize."]
        ])),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let extractText = Tool(
        name: "extract_text",
        description: "Fast OCR-only extraction. Use when only visible text is needed. Returns verbatim text blocks in reading order with approximate positions; no full visual reasoning is performed.",
        inputSchema: schema(properties: imageProperties(extra: [
            "languages": [
                "type": "array",
                "items": ["type": "string"],
                "description": "Optional OCR language codes such as en-US. Defaults to automatic/system recognition."
            ]
        ])),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let askAboutImage = Tool(
        name: "ask_about_image",
        description: "Answer a targeted follow-up question about one image using on-device visual evidence. Prefer this over re-running a full description when the user or agent asks a specific question.",
        inputSchema: schema(properties: imageProperties(extra: [
            "question": ["type": "string", "description": "The exact visual question to answer."],
            "detail": detailSchema
        ]), required: ["question"]),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let describeUI = Tool(
        name: "describe_ui",
        description: "Specialist analysis for UI screenshots, design mockups, and error dialogs. Returns component hierarchy, labels, layout/spacing, colors, visible states, and visible errors grounded in the pixels.",
        inputSchema: schema(properties: imageProperties(extra: [
            "detail": detailSchema,
            "focus": ["type": "string", "description": "Optional component, region, or defect to prioritize."]
        ])),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let describeImages = Tool(
        name: "describe_images",
        description: "Analyze up to eight images in one batch. Returns one structured result per image and can compare meaningful differences when `comparison` is true.",
        inputSchema: schema(properties: [
            "paths": [
                "type": "array",
                "items": ["type": "string"],
                "description": "Local image/PDF paths. Preferred input."
            ],
            "base64_images": [
                "type": "array",
                "items": ["type": "string"],
                "description": "Raw base64 image strings or complete data URLs when paths are unavailable."
            ],
            "detail": detailSchema,
            "comparison": ["type": "boolean", "description": "Include a cross-image comparison.", "default": false]
        ]),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let checkAvailability = Tool(
        name: "check_availability",
        description: "Report whether Apple Intelligence and the vision-capable on-device system model are available, with OS details and remediation steps. Call for setup, diagnostics, or before depending on image analysis.",
        inputSchema: schema(properties: [:]),
        annotations: .init(readOnlyHint: true, openWorldHint: false)
    )

    static let clearCache = Tool(
        name: "clear_cache",
        description: "Delete Sightloom's local analysis-result cache. This does not delete user images. Use when the user asks to clear cached image analyses or reduce local storage.",
        inputSchema: schema(properties: [:]),
        annotations: .init(readOnlyHint: false, destructiveHint: true, idempotentHint: true, openWorldHint: false)
    )

    private static let detailSchema: Value = [
        "type": "string",
        "enum": .array(DetailLevel.allCases.map { .string($0.rawValue) }),
        "description": "Output detail level. brief is fastest/smallest; standard is the default; detailed is for complex diagrams or UI."
    ]

    private static func imageProperties(extra: [String: Value]) -> [String: Value] {
        var properties: [String: Value] = [
            "path": [
                "type": "string",
                "description": "Absolute or ~-relative local path to a PNG, JPEG, HEIC, WebP, GIF, TIFF, or PDF. Preferred because it avoids copying large payloads."
            ],
            "base64": [
                "type": "string",
                "description": "Raw base64 image bytes or a complete base64 data URL. Use only when no local file path exists."
            ]
        ]
        properties.merge(extra) { _, new in new }
        return properties
    }

    private static func schema(properties: [String: Value], required: [String] = []) -> Value {
        [
            "type": "object",
            "properties": .object(properties),
            "required": .array(required.map { .string($0) }),
            "additionalProperties": false
        ]
    }
}
