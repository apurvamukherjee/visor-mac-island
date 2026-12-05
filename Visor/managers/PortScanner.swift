import Darwin
import Foundation

/// The local servers you have running, for the Dev tab. Scans only while the
/// tab is on screen (the view drives it), never in the background.
@MainActor
final class PortScanner: ObservableObject {
    static let shared = PortScanner()

    @Published private(set) var ports: [ListeningPort] = []
    @Published private(set) var stopping: Set<Int32> = []

    private init() {}

    func scan() async {
        let found = await Task.detached(priority: .utility) { Self.read() }.value
        if found != ports { ports = found }
    }

    /// Asks it to quit, then insists if it's still there after 3 s.
    func stop(_ port: ListeningPort) {
        let pid = port.pid
        guard pid > 1, !stopping.contains(pid) else { return }
        stopping.insert(pid)
        kill(pid, SIGTERM)
        Task {
            try? await Task.sleep(for: .seconds(3))
            if kill(pid, 0) == 0 { kill(pid, SIGKILL) }
            stopping.remove(pid)
            await scan()
        }
    }

    // MARK: - Reading

    nonisolated private static func read() -> [ListeningPort] {
        guard let listing = run(["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"]) else { return [] }
        let ports = ListeningPorts.parse(listing).filter { executablePath($0.pid).map { ListeningPorts.isDeveloperProcess(path: $0) } ?? true }
        guard !ports.isEmpty else { return [] }
        let pids = Set(ports.map(\.pid)).map(String.init).joined(separator: ",")
        let folders = run(["-a", "-d", "cwd", "-Fn", "-p", pids]).map { ListeningPorts.parseFolders($0) } ?? [:]
        return ports.map { port in
            var port = port
            port.folder = folders[port.pid]
            return port
        }
    }

    nonisolated private static func run(_ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        // Read before waiting: a full pipe would otherwise stall lsof.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }

    nonisolated private static func executablePath(_ pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}
