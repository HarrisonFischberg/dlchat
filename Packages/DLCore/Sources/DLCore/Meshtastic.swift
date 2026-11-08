import Foundation

/// The Meshtastic phone API over Bluetooth, only as far as DLChat needs it: ask the radio for its
/// state, send a sealed DLChat message as a private-app broadcast, and read what arrives. Written for
/// DLChat from the protocol's public description (message and field numbers, Bluetooth UUIDs); it
/// contains no Meshtastic code. Protobuf encoding by hand: varints, fixed32 and length-delimited fields.
public enum Meshtastic {
    /// Meshtastic sets aside port numbers from 256 for private applications.
    public static let privateAppPort = 256
    public static let broadcast: UInt32 = 0xFFFF_FFFF
    /// The most app data one Meshtastic packet carries.
    public static let maxPayload = 233
    public static let defaultHops: UInt32 = 3

    /// ToRadio { want_config_id }: the radio answers with its state, then config_complete_id = id.
    public static func wantConfig(id: UInt32) -> Data {
        var w = Writer()
        w.varint(field: 3, UInt64(id))
        return w.data
    }

    /// ToRadio { packet: MeshPacket { to: broadcast, channel, decoded: Data { portnum, payload }, id, hop_limit } }
    public static func broadcastPacket(payload: Data, id: UInt32, channel: UInt32 = 0, hops: UInt32 = defaultHops) throws -> Data {
        guard !payload.isEmpty, payload.count <= maxPayload else { throw MeshtasticError.payloadSize(payload.count) }
        var inner = Writer()
        inner.varint(field: 1, UInt64(privateAppPort))
        inner.bytes(field: 2, payload)
        var packet = Writer()
        packet.fixed32(field: 2, broadcast)
        if channel != 0 { packet.varint(field: 3, UInt64(channel)) }
        packet.bytes(field: 4, inner.data)
        packet.fixed32(field: 6, id)
        packet.varint(field: 9, UInt64(hops))
        var toRadio = Writer()
        toRadio.bytes(field: 1, packet.data)
        return toRadio.data
    }

    /// What one FromRadio read holds, as far as DLChat cares.
    public enum FromRadio: Equatable {
        /// A packet the radio could open (its channel key), with the app port and data.
        case packet(from: UInt32, port: Int, payload: Data)
        case myInfo(nodeNum: UInt32)
        case nodeInfo(num: UInt32, longName: String, shortName: String, isLicensed: Bool)
        case configComplete(id: UInt32)
        case rebooted
        case other
    }

    /// Parses a FromRadio message. nil only for malformed bytes.
    public static func parse(_ data: Data) -> FromRadio? {
        guard let fields = Reader.fields(data) else { return nil }
        for field in fields {
            switch (field.number, field.value) {
            case (2, .bytes(let packet)):
                guard let p = Reader.fields(packet) else { return nil }
                let from = p.fixed32(1) ?? 0
                guard let decoded = p.bytes(4), let d = Reader.fields(decoded) else { return .other }  // encrypted for a channel we lack
                return .packet(from: from, port: Int(d.varint(1) ?? 0), payload: d.bytes(2) ?? Data())
            case (3, .bytes(let info)):
                guard let m = Reader.fields(info) else { return nil }
                return .myInfo(nodeNum: UInt32(truncatingIfNeeded: m.varint(1) ?? 0))
            case (4, .bytes(let info)):
                guard let n = Reader.fields(info) else { return nil }
                let user = n.bytes(2).flatMap(Reader.fields) ?? []
                return .nodeInfo(num: UInt32(truncatingIfNeeded: n.varint(1) ?? 0),
                                 longName: user.string(2) ?? "", shortName: user.string(3) ?? "",
                                 isLicensed: (user.varint(6) ?? 0) != 0)
            case (7, .varint(let id)):
                return .configComplete(id: UInt32(truncatingIfNeeded: id))
            case (8, .varint):
                return .rebooted
            default:
                continue
            }
        }
        return .other
    }

    // MARK: Protobuf

    public struct Writer {
        public private(set) var data = Data()
        public init() {}

        public mutating func varint(field: Int, _ value: UInt64) {
            raw(UInt64(field << 3 | 0)); raw(value)
        }
        public mutating func fixed32(field: Int, _ value: UInt32) {
            raw(UInt64(field << 3 | 5))
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        public mutating func bytes(field: Int, _ value: Data) {
            raw(UInt64(field << 3 | 2)); raw(UInt64(value.count)); data.append(value)
        }
        private mutating func raw(_ value: UInt64) {
            var v = value
            while v >= 0x80 { data.append(UInt8(v & 0x7F) | 0x80); v >>= 7 }
            data.append(UInt8(v))
        }
    }

    public enum Value: Equatable { case varint(UInt64), fixed64(UInt64), bytes(Data), fixed32(UInt32) }
    public struct Field: Equatable {
        public let number: Int, value: Value
        public init(number: Int, value: Value) { self.number = number; self.value = value }
    }

    public enum Reader {
        /// Every top-level field, or nil if the bytes are not a well-formed protobuf message.
        public static func fields(_ data: Data) -> [Field]? {
            let b = [UInt8](data)
            var i = 0, out: [Field] = []
            func varint() -> UInt64? {
                var result: UInt64 = 0, shift: UInt64 = 0
                while i < b.count, shift < 64 {
                    let byte = b[i]; i += 1
                    result |= UInt64(byte & 0x7F) << shift
                    if byte & 0x80 == 0 { return result }
                    shift += 7
                }
                return nil
            }
            while i < b.count {
                guard let key = varint(), key >> 3 > 0 else { return nil }
                let number = Int(key >> 3)
                switch key & 7 {
                case 0:
                    guard let v = varint() else { return nil }
                    out.append(Field(number: number, value: .varint(v)))
                case 1:
                    guard i + 8 <= b.count else { return nil }
                    let v = (0..<8).reduce(UInt64(0)) { $0 | UInt64(b[i + $1]) << (8 * UInt64($1)) }
                    i += 8; out.append(Field(number: number, value: .fixed64(v)))
                case 2:
                    guard let len = varint(), len <= UInt64(b.count - i) else { return nil }
                    out.append(Field(number: number, value: .bytes(Data(b[i..<(i + Int(len))])))); i += Int(len)
                case 5:
                    guard i + 4 <= b.count else { return nil }
                    let v = (0..<4).reduce(UInt32(0)) { $0 | UInt32(b[i + $1]) << (8 * UInt32($1)) }
                    i += 4; out.append(Field(number: number, value: .fixed32(v)))
                default:
                    return nil  // groups (3, 4) are not used by Meshtastic
                }
            }
            return out
        }
    }
}

public enum MeshtasticError: Error, Equatable { case payloadSize(Int) }

extension Array where Element == Meshtastic.Field {
    public func varint(_ n: Int) -> UInt64? { for f in self where f.number == n { if case .varint(let v) = f.value { return v } }; return nil }
    public func fixed32(_ n: Int) -> UInt32? { for f in self where f.number == n { if case .fixed32(let v) = f.value { return v } }; return nil }
    public func bytes(_ n: Int) -> Data? { for f in self where f.number == n { if case .bytes(let v) = f.value { return v } }; return nil }
    public func string(_ n: Int) -> String? { bytes(n).map { String(decoding: $0, as: UTF8.self) } }
}
