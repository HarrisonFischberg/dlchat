import CryptoKit
import Foundation

/// What a nearby phone sends: one hop count byte, then the sealed frame bytes. Nothing else, so a
/// relay phone learns nothing about the group, the room, the sender or the text.
public enum NearbyWire {
    public static let maxBytes = 1024

    public static func wire(frame: Data, ttl: UInt8) -> Data {
        Data([ttl]) + frame
    }

    /// The hop count and frame bytes, or nil when the bytes are too large or cannot be a frame.
    /// A hop count above `RelayStore.startTTL` is lowered to it, so a nearby phone cannot make a frame travel further.
    public static func parse(_ data: Data) -> (ttl: UInt8, frame: Data)? {
        guard data.count > 1, data.count <= maxBytes else { return nil }
        let frame = Data(data.dropFirst())
        guard Modem.frame(from: frame) != nil else { return nil }
        return (min(data[data.startIndex], RelayStore.startTTL), frame)
    }
}

/// One frame held for forwarding. `id` is a SHA-256 of the frame bytes.
public struct RelayEntry: Codable, Equatable {
    public let id: String
    public let frame: Data
    /// Hops this frame may still make. Zero means it can be read here but is not passed on.
    public let ttl: UInt8
    public let receivedAt: Date
    public let expiresAt: Date
}

public enum OfferResult: Equatable {
    case stored
    /// Already held, so not stored or forwarded again.
    case duplicate
}

/// Frames this phone holds to pass to other phones nearby. Opaque: nothing here is decrypted.
/// A frame is dropped 24 hours after it arrived, and the same frame is never held twice.
public struct RelayStore: Codable, Equatable {
    public static let lifetime: TimeInterval = 24 * 3600
    public static let maxEntries = 200
    /// Hops a message made on this phone may take.
    public static let startTTL: UInt8 = 4

    public private(set) var entries: [RelayEntry] = []

    public init() {}

    public static func id(of frame: Data) -> String {
        SHA256.hash(data: frame).map { String(format: "%02x", $0) }.joined()
    }

    /// Takes a frame in. Expired frames go first, then the oldest if the store is full.
    @discardableResult
    public mutating func offer(frame: Data, ttl: UInt8, now: Date = Date()) -> OfferResult {
        prune(now: now)
        let id = Self.id(of: frame)
        if entries.contains(where: { $0.id == id }) { return .duplicate }
        entries.append(RelayEntry(
            id: id, frame: frame, ttl: ttl, receivedAt: now, expiresAt: now.addingTimeInterval(Self.lifetime)))
        if entries.count > Self.maxEntries {
            entries.sort { $0.receivedAt < $1.receivedAt }
            entries.removeFirst(entries.count - Self.maxEntries)
        }
        return .stored
    }

    /// A message sent from this phone, so it is not stored again when a neighbour hands it back.
    @discardableResult
    public mutating func originate(frame: Data, now: Date = Date()) -> OfferResult {
        offer(frame: frame, ttl: Self.startTTL, now: now)
    }

    public mutating func prune(now: Date = Date()) {
        entries.removeAll { $0.expiresAt <= now }
    }

    /// Wire messages to offer a neighbour, each with one hop used.
    public func outgoing(now: Date = Date()) -> [Data] {
        entries.filter { $0.expiresAt > now && $0.ttl > 0 }
            .map { NearbyWire.wire(frame: $0.frame, ttl: $0.ttl - 1) }
    }

    public mutating func removeAll() { entries = [] }
}

extension Composer {
    /// The frame bytes of a sealed message for Nearby and Chat (128-bit tag, as QR and tones).
    /// `replyTo`: the earlier message this answers; `callSign`: the sender's. Both are sealed in after
    /// the text, in that order (see `ReplyTo`, `CallSign`), after any punctuation marks.
    public static func composeNearby(
        text: String, keys: Keys, sentAt: Date = Date(), flags: UInt8 = 0, replyTo: ReplyTo? = nil, callSign: CallSign? = nil
    ) throws -> Data {
        let tagBits = QRTransport.tagBits
        // Encrypted words or sound posted in Chat go as raw frame bits, not spelled out letter by letter.
        // Other text keeps its ! ? . , (see `Punctuation`).
        var coded = try ChatCarry.parse(text).map { try ChatCarry.body($0) } ?? Punctuation.encode(text)
        if let replyTo { coded.append(replyTo.bits) }
        if let callSign { coded.append(callSign.bits) }
        let body = WordCodec.pad(coded, tagBits: tagBits)
        let frame = try Frame.seal(body: body, flags: flags, sentAt: sentAt, keys: keys, tagBits: tagBits)
        return Data(frame.bits.bytes)
    }
}

extension Receiver {
    /// Opens a Nearby wire message. Nil if it is not a frame or no key set authenticates it.
    public static func readNearby(wire: Data, trying keys: [Keys]) -> ReadMessage? {
        guard let parsed = NearbyWire.parse(wire) else { return nil }
        return readTone(payload: parsed.frame, trying: keys)
    }
}
