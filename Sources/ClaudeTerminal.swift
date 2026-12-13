import Foundation
import Darwin

/// Claude Code renders /usage only on an interactive terminal. Use our own short-lived
/// terminal pair. Never attach to the user's terminal or send input to prompts.
enum ClaudeTerminal {
    // Select a directory that Claude Code has already been allowed to start in.
    // Only decode the per-directory trust flag. Never accept a trust prompt.
    private struct Roots: Decodable {
        struct Project: Decodable { let hasTrustDialogAccepted: Bool? }
        let projects: [String: Project]
    }

    static func workingDirectory(home: URL) -> URL? {
        let config = home.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: config),
              let roots = try? JSONDecoder().decode(Roots.self, from: data) else { return nil }
        let fm = FileManager.default
        let candidates = roots.projects.filter { $0.value.hasTrustDialogAccepted == true }
            .keys.sorted { ($0.count, $0) < ($1.count, $1) }
        for path in candidates where path == home.path || path.hasPrefix(home.path + "/") {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            var directory: ObjCBool = false
            if url.resolvingSymlinksInPath().path == path,
               fm.fileExists(atPath: path, isDirectory: &directory), directory.boolValue,
               fm.isExecutableFile(atPath: path) {
                return url
            }
        }
        return nil
    }

    static var executable: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let possible = [home.appendingPathComponent(".local/bin/claude").path,
                        "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        return possible.first(where: FileManager.default.isExecutableFile(atPath:)).map { URL(fileURLWithPath: $0) }
    }

    static func usage(executable: URL) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var parent: Int32 = -1
        var child: Int32 = -1
        var size = winsize(ws_row: 64, ws_col: 140, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&parent, &child, nil, nil, &size) == 0 else { return nil }
        _ = fcntl(parent, F_SETFD, FD_CLOEXEC)
        let tty = FileHandle(fileDescriptor: child, closeOnDealloc: true)
        defer { close(parent); try? tty.close() }

        let task = Process()
        task.executableURL = executable
        guard let cwd = workingDirectory(home: home) else { return nil }
        task.currentDirectoryURL = cwd
        task.arguments = ["--safe-mode", "--ax-screen-reader", "--no-chrome", "/usage"]
        task.standardInput = tty
        task.standardOutput = tty
        task.standardError = tty
        task.environment = [
            "HOME": home.path,
            "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + home.path + "/.local/bin",
            "LANG": "en_US.UTF-8", "TERM": "xterm-256color", "USER": NSUserName(),
            "TMPDIR": NSTemporaryDirectory(),
            "DISABLE_AUTOUPDATER": "1", "DISABLE_TELEMETRY": "1",
            "CLAUDE_CODE_DISABLE_TERMINAL_TITLE": "1"
        ]
        let ended = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in ended.signal() }
        do { try task.run() } catch { return nil }
        try? tty.close()
        defer {
            if task.isRunning {
                task.terminate()
                if ended.wait(timeout: .now() + .milliseconds(550)) == .timedOut, task.isRunning {
                    kill(task.processIdentifier, SIGKILL)
                }
            }
        }
        var descriptor = pollfd(fd: parent, events: Int16(POLLIN), revents: 0)
        var buffer = [UInt8](repeating: 0, count: 16384)
        var output = Data()
        let clock = ProcessInfo.processInfo
        let end = clock.systemUptime + 12
        var ready: TimeInterval?
        while clock.systemUptime < end && output.count < 1_500_000 {
            if let ready, clock.systemUptime > ready { break }
            let status = poll(&descriptor, 1, 100)
            if status < 0 && errno == EINTR { continue }
            if status < 0 { break }
            if status == 0 { if !task.isRunning { break }; continue }
            let count = read(parent, &buffer, buffer.count)
            guard count > 0 else { break }
            output.append(contentsOf: buffer.prefix(count))
            if ready == nil && output.contains(37) {
                let plain = clean(output).lowercased()
                if plain.contains("current session") && plain.contains("current week") {
                    ready = clock.systemUptime + 0.4
                }
            }
        }
        return clean(output)
    }

    static func clean(_ data: Data) -> String {
        let raw = String(decoding: data, as: UTF8.self)
        return raw
            .replacingOccurrences(of: #"\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\x1B\[[0-9;]*[HEFfBd]"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\x1B\[[0-9;]*[CG]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\x1B\[[0-?]*[ -/]*[@-~]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[\t ]+"#, with: " ", options: .regularExpression)
    }
}
