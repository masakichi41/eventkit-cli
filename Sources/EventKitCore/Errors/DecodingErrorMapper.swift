import Foundation

/// Converts Swift's opaque `DecodingError` into a self-describing ``AppError``.
///
/// AI agents act on the error text alone, so a bare
/// `"The data couldn't be read because it is missing."` is useless. This mapper
/// extracts the offending field (the coding path joined with dots, e.g.
/// `location.proximity`), states what is wrong, and attaches a field-specific
/// hint plus `details.field` so the caller knows exactly what to fix.
///
/// This is the single place JSON decode failures are turned into `AppError`.
public enum DecodingErrorMapper {
    /// Map an arbitrary decode failure to a `JSON_INPUT_INVALID` ``AppError``.
    ///
    /// `DecodingError` cases are decomposed individually. Any other error
    /// (e.g. a low-level read failure surfaced as `Error`) falls back to a
    /// generic JSON-invalid message.
    public static func appError(from error: Error) -> AppError {
        guard let decodingError = error as? DecodingError else {
            return .jsonInputInvalid(
                message: "JSON decode error: \(error.localizedDescription)"
            )
        }
        return appError(from: decodingError)
    }

    public static func appError(from error: DecodingError) -> AppError {
        switch error {
        case let .keyNotFound(key, context):
            // The missing key is NOT part of context.codingPath; append it.
            // Appending a key always yields a non-empty path.
            let field = fieldPath(context.codingPath + [key]) ?? key.stringValue
            return fieldError(message: "Missing required field: \(field)", field: field)

        case let .typeMismatch(type, context):
            let field = fieldPath(context.codingPath)
            let expected = jsonTypeName(for: type)
            let message: String
            if let field {
                message = "Field '\(field)' has wrong type (expected \(expected))"
            } else {
                message = "Value has wrong type (expected \(expected))"
            }
            return fieldError(message: message, field: field)

        case let .valueNotFound(type, context):
            let field = fieldPath(context.codingPath)
            let expected = jsonTypeName(for: type)
            let message: String
            if let field {
                message = "Field '\(field)' must not be null (expected \(expected))"
            } else {
                message = "Value must not be null (expected \(expected))"
            }
            return fieldError(message: message, field: field)

        case let .dataCorrupted(context):
            // The synthesized decoder for a `RawRepresentable` enum reports an
            // invalid case as `dataCorrupted` with a non-empty codingPath and a
            // "Cannot initialize <Type> from invalid <Kind> value <value>"
            // description. Treat that as an invalid-enum-value error so the
            // caller learns which field and value were rejected.
            if let field = fieldPath(context.codingPath),
               let invalidValue = invalidEnumValue(in: context.debugDescription) {
                var message = "Field '\(field)' has invalid value '\(invalidValue)'"
                if let allowed = allowedValues(forField: field) {
                    message += " (expected one of: \(allowed))"
                }
                return fieldError(message: message, field: field)
            }
            // Otherwise this is a JSON syntax / structural problem.
            let detail = syntaxDetail(from: context)
            let message = detail.map { "Invalid JSON syntax: \($0)" } ?? "Invalid JSON syntax"
            return .jsonInputInvalid(
                message: message,
                hint: "Provide syntactically valid JSON."
            )

        @unknown default:
            return .jsonInputInvalid(
                message: "JSON decode error: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Field-specific error assembly

    /// A `JSON_INPUT_INVALID` error carrying the offending field in both the
    /// hint and `details.field`, so an agent can fix exactly that field.
    private static func fieldError(message: String, field: String?) -> AppError {
        guard let field else {
            return .jsonInputInvalid(message: message)
        }
        return .jsonInputInvalid(
            message: message,
            details: ["field": field],
            hint: "Fix the field '\(field)' in the input JSON."
        )
    }

    // MARK: - Coding path helpers

    /// Dot-join a coding path into a field name. Array indices render as
    /// `[n]` so e.g. `alarms[0].offsetMinutes` is unambiguous. Returns nil for
    /// an empty path (the error is about the document root).
    private static func fieldPath(_ keys: [CodingKey]) -> String? {
        guard !keys.isEmpty else { return nil }

        var result = ""
        for key in keys {
            if let index = key.intValue {
                result += "[\(index)]"
            } else {
                if !result.isEmpty { result += "." }
                result += key.stringValue
            }
        }
        return result
    }

    // MARK: - Type name mapping

    /// A JSON-flavoured name for an expected Swift type, since agents think in
    /// JSON types, not Swift ones.
    private static func jsonTypeName(for type: Any.Type) -> String {
        switch type {
        case is String.Type:
            return "String"
        case is Bool.Type:
            return "Bool"
        case is Int.Type, is Int8.Type, is Int16.Type, is Int32.Type, is Int64.Type,
             is UInt.Type, is UInt8.Type, is UInt16.Type, is UInt32.Type, is UInt64.Type:
            return "Int"
        case is Double.Type, is Float.Type:
            return "Number"
        default:
            // Composite types decode from a JSON object or array; the raw Swift
            // name (e.g. "Array<String>") is more useful than nothing.
            return String(describing: type)
        }
    }

    // MARK: - dataCorrupted parsing

    /// Extract the rejected value from a synthesized-enum decode failure such as
    /// "Cannot initialize Priority from invalid String value urgent".
    private static func invalidEnumValue(in description: String) -> String? {
        let marker = "from invalid "
        guard let markerRange = description.range(of: marker) else { return nil }
        // After the marker: "<Kind> value <value>"
        let remainder = description[markerRange.upperBound...]
        guard let valueRange = remainder.range(of: "value ") else { return nil }
        let value = remainder[valueRange.upperBound...].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    /// Best-effort human detail for a JSON syntax error (e.g. the location of
    /// the unexpected character), pulled from the underlying Cocoa error.
    private static func syntaxDetail(from context: DecodingError.Context) -> String? {
        if let underlying = context.underlyingError as NSError? {
            if let description = underlying.userInfo[NSDebugDescriptionErrorKey] as? String,
               !description.isEmpty {
                return description
            }
            if !underlying.localizedDescription.isEmpty {
                return underlying.localizedDescription
            }
        }
        let trimmed = context.debugDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Enum field registry

    /// Allowed values for fields whose JSON value is a string but is validated
    /// against a fixed set. Used to enrich an invalid-enum-value message with
    /// the expected options. Field names use the dotted coding path form.
    private static func allowedValues(forField field: String) -> String? {
        switch field {
        case "priority":
            return Priority.allCases.map(\.rawValue).joined(separator: ", ")
        case "location.proximity", "proximity":
            return "enter, leave"
        default:
            return nil
        }
    }
}
