import Foundation

/// One Cast v2 message: a protobuf `CastMessage` behind a 4-byte big-endian
/// length. Only string payloads are used, so this covers the handful of
/// fields Cast needs instead of pulling in a protobuf library.
struct CastFrame: Equatable {
    var source: String
    var destination: String
    var namespace: String
    var payload: String

    /// The receiver drops anything larger.
    static let maxLength = 64 * 1024

    func encoded() -> Data {
        var body: [UInt8] = [0x08, 0x00]  // protocol_version CASTV2_1_0
        Self.appendString(2, source, to: &body)
        Self.appendString(3, destination, to: &body)
        Self.appendString(4, namespace, to: &body)
        body += [0x28, 0x00]  // payload_type STRING
        Self.appendString(6, payload, to: &body)
        let length = UInt32(body.count).bigEndian
        return withUnsafeBytes(of: length) { Data($0) } + body
    }

    /// Decodes a message body, without its length prefix.
    init?(body: Data) {
        let bytes = [UInt8](body)
        var index = 0
        var strings: [UInt64: String] = [:]
        while index < bytes.count {
            guard let key = Self.varint(bytes, &index) else { return nil }
            switch key & 7 {
            case 0:
                guard Self.varint(bytes, &index) != nil else { return nil }
            case 2:
                guard let length = Self.varint(bytes, &index),
                      length <= UInt64(bytes.count - index) else { return nil }
                let end = index + Int(length)
                // Field 7 is payload_binary, which Cast media never uses.
                if key >> 3 != 7 {
                    guard let string = String(bytes: bytes[index..<end], encoding: .utf8) else { return nil }
                    strings[key >> 3] = string
                }
                index = end
            default:
                return nil
            }
        }
        guard let namespace = strings[4] else { return nil }
        self.init(source: strings[2] ?? "", destination: strings[3] ?? "", namespace: namespace, payload: strings[6] ?? "")
    }

    init(source: String, destination: String, namespace: String, payload: String) {
        self.source = source
        self.destination = destination
        self.namespace = namespace
        self.payload = payload
    }

    private static func appendString(_ field: UInt8, _ string: String, to bytes: inout [UInt8]) {
        bytes.append(field << 3 | 2)
        var length = UInt64(string.utf8.count)
        while length >= 0x80 {
            bytes.append(UInt8(length & 0x7f) | 0x80)
            length >>= 7
        }
        bytes.append(UInt8(length))
        bytes += string.utf8
    }

    private static func varint(_ bytes: [UInt8], _ index: inout Int) -> UInt64? {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count, shift < 64 {
            let byte = bytes[index]
            index += 1
            value |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        return nil
    }
}
