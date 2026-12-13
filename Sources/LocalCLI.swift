import Foundation
import Darwin

/// Run a known CLI without a shell, inheriting its normal login but no project directory.
/// Call from a worker queue. A prompt, a blocked pipe, or a detached child must not
/// leave the dashboard waiting indefinitely.
enum LocalCLI {
    static func run(executable: URL, arguments: [String], input: Data? = nil,
                    timeout: TimeInterval = 12, until: ((Data) -> Bool)? = nil) -> Data? {
        let task = Process()
        let home = FileManager.default.homeDirectoryForCurrentUser
        task.executableURL = executable
        task.currentDirectoryURL = home
        task.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = home.path
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + home.appendingPathComponent(".local/bin").path
        env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        env["NO_COLOR"] = "1"
        task.environment = env
        let output = Pipe()
        let commands = Pipe()
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        if input != nil { task.standardInput = commands } else { task.standardInput = FileHandle.nullDevice }
        let finished = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in finished.signal() }
        do { try task.run() } catch { return nil }
        let writer = commands.fileHandleForWriting
        let reader = output.fileHandleForReading
        defer {
            try? writer.close()
            try? reader.close()
            if task.isRunning {
                task.terminate()
                if finished.wait(timeout: .now() + .milliseconds(350)) == .timedOut, task.isRunning {
                    kill(task.processIdentifier, SIGKILL)
                }
            }
        }
        if let input {
            guard input.count < 4096 else { return nil }
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            do { try writer.write(contentsOf: input) } catch { return nil }
        }
        if until == nil { try? writer.close() }
        let end = ProcessInfo.processInfo.systemUptime + timeout
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: 16384)
        var desc = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
        while ProcessInfo.processInfo.systemUptime < end {
            let status = poll(&desc, 1, 100)
            if status < 0 && errno == EINTR { continue }
            if status < 0 { return nil }
            if status == 0 { continue }
            let n = read(desc.fd, &buffer, buffer.count)
            if n < 0 && errno == EINTR { continue }
            if n < 0 { return nil }
            if n == 0 {
                guard finished.wait(timeout: .now() + 1) == .success,
                      task.terminationStatus == 0, until == nil else { return nil }
                return result
            }
            result.append(contentsOf: buffer.prefix(n))
            if result.count > 2 * 1024 * 1024 { return nil }
            if until?(result) == true {
                try? writer.close()
                _ = finished.wait(timeout: .now() + 1)
                return result
            }
        }
        return nil
    }
}
