import ArgumentParser
import EventKitCore
import Foundation

public struct JSONInputOptions: ParsableArguments {
    @Option(name: .long, help: "Inline JSON string")
    public var inputJson: String?

    @Option(name: .long, help: "Path to JSON file")
    public var inputFile: String?

    @Flag(name: .long, help: "Read JSON from stdin")
    public var inputStdin = false

    public init() {}

    public func readJSON() throws -> Data {
        let enabled = [inputJson != nil, inputFile != nil, inputStdin].filter { $0 }
        guard enabled.count == 1 else {
            throw AppError.invalidArgument(
                message: "Exactly one of --input-json, --input-file, or --input-stdin is required"
            )
        }

        if let inputJson {
            guard let data = inputJson.data(using: .utf8) else {
                throw AppError.jsonInputInvalid(message: "Invalid UTF-8 in --input-json")
            }
            return data
        }

        if let inputFile {
            do {
                return try Data(contentsOf: URL(fileURLWithPath: inputFile))
            } catch {
                throw AppError.ioFailed(
                    message: "Cannot read JSON input file: \(inputFile)",
                    details: ["path": inputFile],
                    hint: "Check that the file exists and is readable, or pass the JSON with --input-json / --input-stdin."
                )
            }
        }

        return FileHandle.standardInput.readDataToEndOfFile()
    }

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try readJSON()
        do {
            return try JSONCoding.decoder.decode(type, from: data)
        } catch {
            // Decompose DecodingError into a field-specific, self-recovering
            // AppError. Centralized in DecodingErrorMapper.
            throw DecodingErrorMapper.appError(from: error)
        }
    }
}
