import EventKitCore
import Foundation

enum CommandSupport {
    static func run(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch let error as AppError {
            OutputWriter.writeError(error)
            Foundation.exit(error.exitCode)
        } catch {
            let wrapped = AppError.internalError(message: error.localizedDescription)
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
        }
    }
}
