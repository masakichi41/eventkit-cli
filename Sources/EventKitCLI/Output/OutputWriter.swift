import EventKitCore
import Foundation

public enum OutputWriter {
    public static func writeSuccess<T: Encodable>(_ item: T) {
        write(SuccessEnvelope(item: item))
    }

    /// Success response that may carry a non-fatal `warning` and/or a `skipped`
    /// flag. Both are omitted from the JSON when nil, so passing nils yields the
    /// exact same bytes as `writeSuccess(_:)`.
    public static func writeSuccess<T: Encodable>(_ item: T, warning: Warning?, skipped: Bool?) {
        write(SuccessEnvelope(item: item, warning: warning, skipped: skipped))
    }

    public static func writeList<T: Encodable>(
        _ items: [T],
        count: Int,
        hasMore: Bool? = nil,
        resolvedRange: ResolvedRange? = nil
    ) {
        write(ListEnvelope(items: items, count: count, hasMore: hasMore, resolvedRange: resolvedRange))
    }

    public static func writeDeleted(_ id: String) {
        write(DeleteEnvelope<NoDeletedItem>(deletedId: id))
    }

    public static func writeDeleted<T: Encodable>(_ id: String, item: T?) {
        write(DeleteEnvelope(deletedId: id, deletedItem: item))
    }

    public static func writeError(_ error: AppError) {
        write(
            ErrorEnvelope(
                error: .init(
                    code: error.code,
                    message: error.message,
                    hint: error.hint,
                    details: error.details
                )
            )
        )
    }

    public static func writeRaw<T: Encodable>(_ value: T) {
        write(value)
    }

    private static func write<T: Encodable>(_ value: T) {
        do {
            let data = try JSONCoding.encoder.encode(value)
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        } catch {
            let fallback = ErrorEnvelope(
                error: .init(code: "INTERNAL_ERROR", message: "Failed to encode JSON output")
            )
            let data = (try? JSONCoding.encoder.encode(fallback)) ?? Data("{\"ok\":false}".utf8)
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }
}
