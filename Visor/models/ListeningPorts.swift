import Foundation

// Foundation only, so scripts/check-ports.swift can compile it alone.

/// A local server: something of yours listening on a TCP port.
struct ListeningPort: Identifiable, Equatable {
    let port: Int
    let pid: Int32
    let process: String
    /// The folder it was started in ("my-app"), when that says more than the process name.
    var folder: String?

    var id: Int { port }
    var url: URL? { URL(string: "http://localhost:\(port)") }
}

/// Reads `lsof -F` output. Only fields asked for come back, one per line,
/// each led by its letter: `p` pid, `c` command, `n` name, `f` descriptor.
enum ListeningPorts {
    /// `lsof -nP -iTCP -sTCP:LISTEN -Fpcn`: one entry per port, lowest first.
    static func parse(_ output: String) -> [ListeningPort] {
        var pid: Int32?
        var command = ""
        var found: [Int: ListeningPort] = [:]
        for line in output.split(separator: "\n") {
            guard let field = line.first else { continue }
            let value = line.dropFirst()
            switch field {
            case "p":
                pid = Int32(value)
                command = ""
            case "c":
                command = String(value)
            case "n":
                // "*:3000", "127.0.0.1:5173", "[::1]:8080": the port follows the last colon.
                guard let pid, let colon = value.lastIndex(of: ":"), let port = Int(value[value.index(after: colon)...]),
                      found[port] == nil else { continue }
                found[port] = ListeningPort(port: port, pid: pid, process: command)
            default:
                continue
            }
        }
        return found.values.sorted { $0.port < $1.port }
    }

    /// `lsof -a -d cwd -Fn -p <pids>`: each process's working folder.
    static func parseFolders(_ output: String, home: String = NSHomeDirectory()) -> [Int32: String] {
        var pid: Int32?
        var folders: [Int32: String] = [:]
        for line in output.split(separator: "\n") {
            if line.first == "p" {
                pid = Int32(line.dropFirst())
            } else if line.first == "n", let pid {
                let path = String(line.dropFirst())
                // The home folder or the root says nothing about which project it is.
                guard path != "/", path != home else { continue }
                folders[pid] = URL(fileURLWithPath: path).lastPathComponent
            }
        }
        return folders
    }

    // ponytail: path heuristic for "is this a dev server". Upgrade to a user
    // hide list if someone's real server lives inside an app bundle.
    /// macOS's own listeners (AirPlay on 5000/7000, Handoff) and apps that keep a
    /// port open for themselves aren't servers you started; Docker-style tools are.
    static func isDeveloperProcess(path: String, home: String = NSHomeDirectory()) -> Bool {
        let systemPrefixes = ["/System/", "/usr/libexec/", "/usr/sbin/", "/Library/Apple/"]
        if systemPrefixes.contains(where: path.hasPrefix) { return false }
        // Installed apps (Spotify, an editor's helpers) keep ports for themselves.
        // A runtime that merely ships as a bundle, like Homebrew's Python.app, is not one.
        guard let folder = ["/Applications/", home + "/Applications/"].first(where: path.hasPrefix) else { return true }
        let name = path.dropFirst(folder.count).split(separator: "/").first?.lowercased() ?? ""
        let serverApps = ["docker", "orbstack", "postgres", "redis", "mamp", "xampp", "local", "herd", "dbngin", "rancher"]
        return serverApps.contains { name.hasPrefix($0) }
    }
}
