// Run from the repo root:
//   swiftc -parse-as-library Visor/models/ListeningPorts.swift scripts/check-ports.swift -o /tmp/check-ports \
//     && /tmp/check-ports

@main
enum CheckPorts {
    static func main() {
        let output = """
        p621
        crapportd
        f10
        n*:49553
        p4100
        cnode
        f22
        n*:3000
        f23
        n[::1]:3000
        f24
        n127.0.0.1:5173
        p4200
        cPython
        f3
        n127.0.0.1:8765
        """
        let ports = ListeningPorts.parse(output)
        precondition(ports.map(\.port) == [3000, 5173, 8765, 49553])
        precondition(ports[0] == ListeningPort(port: 3000, pid: 4100, process: "node"))
        precondition(ports[2].process == "Python" && ports[2].pid == 4200)
        precondition(ListeningPorts.parse("").isEmpty)
        precondition(ListeningPorts.parse("n*:3000").isEmpty, "a name before any pid is ignored")

        let folders = ListeningPorts.parseFolders("p4100\nfcwd\nn/Users/me/code/my-app\np4200\nfcwd\nn/Users/me\np5\nfcwd\nn/", home: "/Users/me")
        precondition(folders == [4100: "my-app"])

        precondition(!ListeningPorts.isDeveloperProcess(path: "/usr/libexec/rapportd"))
        precondition(!ListeningPorts.isDeveloperProcess(path: "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter"))
        precondition(!ListeningPorts.isDeveloperProcess(path: "/Applications/Spotify.app/Contents/MacOS/Spotify"))
        precondition(ListeningPorts.isDeveloperProcess(path: "/opt/homebrew/bin/node"))
        precondition(ListeningPorts.isDeveloperProcess(path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend"))
        precondition(!ListeningPorts.isDeveloperProcess(path: "/Users/me/Applications/Figma.app/Contents/MacOS/Figma", home: "/Users/me"))
        precondition(ListeningPorts.isDeveloperProcess(
            path: "/opt/homebrew/Cellar/python@3.14/3.14.7/Frameworks/Python.framework/Versions/3.14/Resources/Python.app/Contents/MacOS/Python"))
        print("port checks passed")
    }
}
