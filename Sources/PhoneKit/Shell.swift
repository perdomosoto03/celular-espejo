import Foundation

public struct ShellResult: Sendable {
    public let status: Int32
    public let output: String
}

/// Runs a command off the main thread and returns stdout and stderr together.
public func run(_ tool: URL, _ arguments: [String], environment: [String: String] = [:], timeout: Double = 15) async -> ShellResult {
    await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
            continuation.resume(returning: runAndWait(tool, arguments, environment: environment, timeout: timeout))
        }
    }
}

public func runAndWait(_ tool: URL, _ arguments: [String], environment: [String: String] = [:], timeout: Double = 15) -> ShellResult {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = tool
    process.arguments = arguments
    process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { return ShellResult(status: -1, output: error.localizedDescription) }
    let killer = DispatchWorkItem { process.terminate() }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    killer.cancel()
    return ShellResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
}
