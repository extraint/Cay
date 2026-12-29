import Foundation

/// Runs the bundled mediaremote-adapter, which can see what any app or website is playing.
/// macOS shares that only with its own programs, so the adapter runs inside its copy of Perl.
@MainActor final class Adapter {
    private static let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl")
    private static let framework = Bundle.main.privateFrameworksURL?.appending(path: "MediaRemoteAdapter.framework")
    private var process: Process?

    private static func make(_ arguments: [String]) -> Process? {
        guard let script, let framework, FileManager.default.fileExists(atPath: framework.path) else { return nil }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path] + arguments
        process.standardError = FileHandle.nullDevice
        return process
    }

    /// Returns false when it can't run at all. `onEnd` is called if it stops later.
    func listen(onLine: @escaping @MainActor (Data) -> Void, onEnd: @escaping @MainActor () -> Void) -> Bool {
        guard let process = Self.make(["stream", "--micros", "--debounce=100"]) else { return false }
        let output = Pipe()
        process.standardOutput = output
        do { try process.run() } catch { return false }
        self.process = process
        let handle = output.fileHandleForReading
        Thread.detachNewThread {
            var rest = Data()
            while case let new = handle.availableData, !new.isEmpty {
                rest.append(new)
                while let end = rest.firstIndex(of: 10) {
                    let line = Data(rest[rest.startIndex..<end])
                    rest = Data(rest[(end + 1)...])
                    DispatchQueue.main.async { MainActor.assumeIsolated { onLine(line) } }
                }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { onEnd() } }
        }
        return true
    }

    func send(_ arguments: [String]) {
        guard let process = Self.make(arguments) else { return }
        process.standardOutput = FileHandle.nullDevice
        try? process.run()
    }

    func stop() { process?.terminate() }
}
