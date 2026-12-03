// Run from the repo root:
//   swiftc -parse-as-library Visor/MediaControllers/CastFrame.swift scripts/check-cast-frame.swift -o /tmp/check-cast-frame \
//     && /tmp/check-cast-frame

import Foundation

@main
enum CheckCastFrame {
    static func main() {
        // Over 127 bytes, so the payload length takes a two-byte varint.
        let long = String(repeating: "é", count: 200)
        for payload in ["{\"type\":\"PING\"}", "", long] {
            let frame = CastFrame(source: "sender-0", destination: "receiver-0", namespace: "urn:x-cast:com.google.cast.tp.heartbeat", payload: payload)
            let data = frame.encoded()
            let length = data.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            precondition(length == data.count - 4)
            precondition(CastFrame(body: data.dropFirst(4)) == frame)
        }

        // A CONNECT as a Cast sender library writes it, byte for byte.
        let connect: [UInt8] = [0x08, 0x00, 0x12, 0x01, 0x61, 0x1a, 0x01, 0x62, 0x22, 0x01, 0x63, 0x28, 0x00, 0x32, 0x02, 0x7b, 0x7d]
        precondition(CastFrame(source: "a", destination: "b", namespace: "c", payload: "{}").encoded().dropFirst(4) == Data(connect))

        // A binary payload (field 7) is skipped; a truncated body is refused.
        precondition(CastFrame(body: Data(connect + [0x3a, 0x01, 0xff]))?.payload == "{}")
        precondition(CastFrame(body: Data(connect.dropLast())) == nil)
        precondition(CastFrame(body: Data([0x08, 0x00])) == nil)

        print("cast frame checks passed")
    }
}
