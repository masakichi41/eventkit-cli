import Darwin
import MachO

/// Makes eventkit its own TCC "responsible process".
///
/// macOS attributes a command-line tool's Calendar / Reminders access to the
/// app that launched it, so every terminal or agent would need its own grant.
/// Responsibility can only be given up at spawn time, so eventkit replaces
/// itself once with `posix_spawn` + `POSIX_SPAWN_SETEXEC`: the PID, stdio,
/// working directory and exit code seen by the caller do not change.
///
/// `responsibility_spawnattrs_setdisclaim` is not a public API (LLDB and Qt
/// Creator use it for the same purpose). It is looked up at run time; if it is
/// missing or the spawn fails, eventkit keeps running under the launching app.
public enum ResponsibleProcess {
    /// Set on the re-executed process so that it happens only once.
    static let marker = "EVENTKIT_RESPONSIBILITY_DISCLAIMED"

    private typealias SetDisclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32

    /// Does not return when the re-exec succeeds.
    public static func disclaimIfNeeded() {
        guard getenv(marker) == nil else {
            unsetenv(marker)
            return
        }
        guard let path = executablePath(),
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim")
        else { return }
        let setDisclaim = unsafeBitCast(symbol, to: SetDisclaim.self)

        var attributes: posix_spawnattr_t?
        guard posix_spawnattr_init(&attributes) == 0 else { return }
        defer { posix_spawnattr_destroy(&attributes) }
        guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETEXEC)) == 0,
              setDisclaim(&attributes, 1) == 0,
              setenv(marker, "1", 1) == 0
        else { return }

        // Only returns on failure.
        _ = posix_spawn(nil, path, nil, &attributes, CommandLine.unsafeArgv, environ)
        unsetenv(marker)
    }

    private static func executablePath() -> String? {
        var size: UInt32 = 0
        _ = _NSGetExecutablePath(nil, &size)
        var buffer = [CChar](repeating: 0, count: Int(size))
        guard _NSGetExecutablePath(&buffer, &size) == 0 else { return nil }
        return String(cString: buffer)
    }
}
