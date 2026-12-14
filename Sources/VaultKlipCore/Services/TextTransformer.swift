import Foundation

public enum TextTransform: String, CaseIterable, Identifiable, Sendable {
    case trimWhitespace
    case uppercase
    case lowercase
    case titleCase
    case prettyPrintJSON
    case minifyJSON
    case urlEncode
    case urlDecode
    case base64Encode
    case base64Decode

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trimWhitespace: return "Trim Whitespace"
        case .uppercase: return "UPPERCASE"
        case .lowercase: return "lowercase"
        case .titleCase: return "Title Case"
        case .prettyPrintJSON: return "Pretty-Print JSON"
        case .minifyJSON: return "Minify JSON"
        case .urlEncode: return "URL Encode"
        case .urlDecode: return "URL Decode"
        case .base64Encode: return "Base64 Encode"
        case .base64Decode: return "Base64 Decode"
        }
    }

    public func apply(_ input: String) -> String? {
        switch self {
        case .trimWhitespace:
            return input.trimmingCharacters(in: .whitespacesAndNewlines)

        case .uppercase:
            return input.uppercased()

        case .lowercase:
            return input.lowercased()

        case .titleCase:
            return input.localizedCapitalized

        case .prettyPrintJSON:
            guard let data = input.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) else {
                return nil
            }
            return String(data: pretty, encoding: .utf8)

        case .minifyJSON:
            guard let data = input.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let mini = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else {
                return nil
            }
            return String(data: mini, encoding: .utf8)

        case .urlEncode:
            return input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)

        case .urlDecode:
            return input.removingPercentEncoding

        case .base64Encode:
            return Data(input.utf8).base64EncodedString()

        case .base64Decode:
            let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty,
                  let data = Data(base64Encoded: cleaned, options: [.ignoreUnknownCharacters]),
                  let decoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            return decoded
        }
    }
}
