import ArgumentParser
import EventKitCore

// `DuplicatePolicy` lives in EventKitCore (which must not depend on
// ArgumentParser), so the CLI-only `--if-duplicate <warn|skip>` parsing
// conformance is added here. Being `RawRepresentable` (String) + `CaseIterable`
// gives ArgumentParser automatic value parsing and an "expected one of" list.
extension DuplicatePolicy: ExpressibleByArgument {}
