import Foundation
import MCP
import SightloomCore

enum ToolArguments {
    static func imageInput(from arguments: [String: Value]?) throws -> ImageInput {
        try ImageInput(
            path: string("path", in: arguments),
            base64: string("base64", in: arguments) ?? string("data", in: arguments)
        )
    }

    static func detail(from arguments: [String: Value]?) throws -> DetailLevel? {
        guard let raw = string("detail", in: arguments) else { return nil }
        guard let detail = DetailLevel(rawValue: raw) else {
            throw MCPError.invalidParams("detail must be one of: brief, standard, detailed")
        }
        return detail
    }

    static func string(_ name: String, in arguments: [String: Value]?) -> String? {
        if let value = arguments?[name]?.stringValue {
            return value
        }
        if let data = arguments?[name]?.dataValue?.1 {
            return data.base64EncodedString()
        }
        return nil
    }

    static func bool(_ name: String, in arguments: [String: Value]?) -> Bool? {
        guard let value = arguments?[name] else { return nil }
        return Bool(value, strict: false)
    }

    static func strings(_ name: String, in arguments: [String: Value]?) -> [String] {
        guard let value = arguments?[name] else { return [] }
        if let array = value.arrayValue {
            return array.compactMap { element in
                if let string = element.stringValue { return string }
                if let data = element.dataValue?.1 { return data.base64EncodedString() }
                return nil
            }
        }
        if let string = value.stringValue {
            return string.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        return []
    }
}
