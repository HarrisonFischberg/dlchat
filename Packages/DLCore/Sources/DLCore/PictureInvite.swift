import CommonCrypto
import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

/// A group invite as a picture: a painted landscape (unique to the group, drawn from a one-way hash of
/// its phrase) inside a mosaic frame that carries the phrase and group name, encrypted with a 4-word
/// password the sender reads out by voice. A copy left in Messages or iCloud is useless without it.
///
/// Frame: 1200 x 1500 px, 15 px tiles, 5 tiles thick. The first 40 tiles alternate light and dark so the
/// reader can tell them apart after compression; then 1,400 tiles hold the payload plus 64 Reed-Solomon
/// bytes, so blur, recompression or a damaged corner still decode. The reader rescales any copy back to
/// 1200 x 1500, so a resized image works; a cropped one (a screenshot) does not.
public enum PictureInvite {
    public static let width = 1200
    public static let height = 1500
    public static let passwordWordCount = 4

    public enum UnlockError: Error, Equatable {
        case wrongPassword
        case damaged
    }

    // MARK: Password

    /// Four random words from the radio word list (40 bits), to be read to the friend by voice.
    public static func makePassword() -> [String] {
        var bytes = [UInt8](repeating: 0, count: passwordWordCount * 2)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess, "no randomness")
        // 1024 divides 65536, so taking the low 10 bits has no bias.
        return (0..<passwordWordCount).map { i in
            WordList.word(at: (Int(bytes[2 * i]) << 8 | Int(bytes[2 * i + 1])) % WordList.count)
        }
    }

    /// Lowercase words joined by single spaces, so "Maple  RIVER" and "maple river" unlock alike.
    public static func normalizePassword(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
    }

    // MARK: Picture

    /// The invite picture. Slow (about half a second): the password is stretched like the phrase is.
    public static func render(phrase: Phrase, name: String, password: String) throws -> CGImage {
        let payload = try seal(phrase: phrase, name: name, password: password)
        let tiles = ReedSolomon.encode(payload, parity: parity).flatMap { (byte: UInt8) -> [Bool] in (0..<8).map { (byte >> UInt8(7 - $0)) & 1 == 1 } }
        let context = makeContext()
        Scene.paint(in: context, rect: CGRect(x: frameWidth, y: frameWidth, width: width - 2 * frameWidth, height: height - 2 * frameWidth),
                    seed: sceneSeed(phrase))
        paintFrame(in: context, data: tiles)
        return context.makeImage()!
    }

    /// The sealed payload from a picture, repaired if needed, or nil when the picture is not an invite,
    /// was cropped, or is too damaged.
    public static func read(_ image: CGImage) -> [UInt8]? {
        let ratio = Double(image.width) / Double(image.height)
        guard abs(ratio - Double(width) / Double(height)) < 0.02 else { return nil }
        let context = makeContext(flipped: false)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let cells = tileCells
        func luminance(_ cell: (x: Int, y: Int)) -> Double {
            var sum = 0.0
            // Centre 7 x 7 pixels of the tile; edges blur most under JPEG.
            for dy in 4..<11 { for dx in 4..<11 {
                let px = cell.x * tile + dx, py = cell.y * tile + dy
                let i = (py * width + px) * 4
                sum += 0.299 * Double(data[i]) + 0.587 * Double(data[i + 1]) + 0.114 * Double(data[i + 2])
            } }
            return sum / 49
        }
        let calibration = cells.prefix(calibrationTiles).map(luminance)
        let light = stride(from: 0, to: calibrationTiles, by: 2).map { calibration[$0] }.reduce(0, +) / Double(calibrationTiles / 2)
        let dark = stride(from: 1, to: calibrationTiles, by: 2).map { calibration[$0] }.reduce(0, +) / Double(calibrationTiles / 2)
        guard light - dark > 40 else { return nil }
        let threshold = (light + dark) / 2
        let bits = cells.dropFirst(calibrationTiles).prefix(codewordBytes * 8).map { luminance($0) > threshold }
        let codeword = stride(from: 0, to: bits.count, by: 8).map { start in
            (0..<8).reduce(UInt8(0)) { $0 << 1 | (bits[start + $1] ? 1 : 0) }
        }
        guard let payload = ReedSolomon.decode(codeword, parity: parity), payload.first == version else { return nil }
        return payload
    }

    /// The phrase and group name inside a payload from `read`. Slow, like `render`.
    public static func unlock(_ payload: [UInt8], password: String) throws -> (phrase: Phrase, name: String) {
        guard payload.count == payloadSize, payload[0] == version else { throw UnlockError.damaged }
        let header = Array(payload[0..<17])
        let key = stretch(password: normalizePassword(password), salt: Array(payload[1..<17]))
        guard let box = try? ChaChaPoly.SealedBox(combined: payload[17...]),
              let plain = try? Array(ChaChaPoly.open(box, using: key, authenticating: header))
        else { throw UnlockError.wrongPassword }
        let count = Int(plain[0])
        guard Phrase.lengths.contains(count) else { throw UnlockError.damaged }
        let indices = (0..<count).map { Int(plain[1 + 2 * $0]) << 8 | Int(plain[2 + 2 * $0]) }
        guard indices.allSatisfy({ $0 < WordList.count }),
              let phrase = try? Phrase.parse(indices.map(WordList.word(at:)).joined(separator: " "))
        else { throw UnlockError.damaged }
        let nameLength = min(Int(plain[nameOffset]), maxNameBytes)
        let name = String(decoding: plain[(nameOffset + 1)..<(nameOffset + 1 + nameLength)], as: UTF8.self)
        return (phrase, name)
    }

    /// PNG bytes for sharing; PNG avoids the first round of JPEG loss.
    public static func pngData(_ image: CGImage) -> Data {
        let out = NSMutableData()
        let destination = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return out as Data
    }

    // MARK: Payload

    static let version: UInt8 = 1
    static let kdfRounds: UInt32 = 600_000
    static let maxNameBytes = 24
    static let nameOffset = 41  // after the word count and up to 20 two-byte word numbers
    static let plainSize = nameOffset + 1 + maxNameBytes  // fixed, so the length says nothing
    static let payloadSize = 1 + 16 + 12 + plainSize + 16  // version, salt, nonce, sealed text, tag
    static let parity = 64
    static let codewordBytes = payloadSize + parity

    static func seal(phrase: Phrase, name: String, password: String) throws -> [UInt8] {
        var plain = [UInt8](repeating: 0, count: plainSize)
        plain[0] = UInt8(phrase.indices.count)
        for (i, index) in phrase.indices.enumerated() {
            plain[1 + 2 * i] = UInt8(index >> 8)
            plain[2 + 2 * i] = UInt8(index & 0xFF)
        }
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.utf8.count > maxNameBytes { trimmed.removeLast() }
        plain[nameOffset] = UInt8(trimmed.utf8.count)
        plain.replaceSubrange((nameOffset + 1)..<(nameOffset + 1 + trimmed.utf8.count), with: trimmed.utf8)
        var salt = [UInt8](repeating: 0, count: 16)
        precondition(SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess, "no randomness")
        let header = [version] + salt
        let key = stretch(password: normalizePassword(password), salt: salt)
        let box = try ChaChaPoly.seal(plain, using: key, authenticating: header)
        return header + Array(box.combined)
    }

    static func stretch(password: String, salt: [UInt8]) -> SymmetricKey {
        let bytes = Array(password.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2), bytes.map { Int8(bitPattern: $0) }, bytes.count, salt, salt.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), kdfRounds, &out, out.count)
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return SymmetricKey(data: out)
    }

    // MARK: Frame

    static let tile = 15
    static let frameTiles = 5
    static let frameWidth = tile * frameTiles
    static let calibrationTiles = 40

    /// Frame tiles in reading order: top-left to bottom-right, rows of the image from the top.
    static let tileCells: [(x: Int, y: Int)] = {
        let columns = width / tile, rows = height / tile
        var cells: [(x: Int, y: Int)] = []
        for y in 0..<rows { for x in 0..<columns
            where x < frameTiles || x >= columns - frameTiles || y < frameTiles || y >= rows - frameTiles {
            cells.append((x, y))
        } }
        precondition(cells.count >= calibrationTiles + codewordBytes * 8, "frame too small")
        return cells
    }()

    /// Bitmap row 0 is the image's top row. `flipped` gives drawing code a top-left origin to match;
    /// reading draws the image unflipped so it lands the right way up.
    private static func makeContext(flipped: Bool = true) -> CGContext {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if flipped {
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
        }
        return context
    }

    private static func paintFrame(in context: CGContext, data: [Bool]) {
        let inner = CGRect(x: frameWidth, y: frameWidth, width: width - 2 * frameWidth, height: height - 2 * frameWidth)
        context.saveGState()
        context.addRect(CGRect(x: 0, y: 0, width: width, height: height))
        context.addRect(inner)
        context.setFillColor(CGColor(red: 0.07, green: 0.09, blue: 0.11, alpha: 1))
        context.fillPath(using: .evenOdd)
        let light = CGColor(red: 0.93, green: 0.89, blue: 0.80, alpha: 1)
        let dark = CGColor(red: 0.18, green: 0.21, blue: 0.26, alpha: 1)
        var filler = SplitMix(seed: 0x51C7)
        for (n, cell) in tileCells.enumerated() {
            let on: Bool
            if n < calibrationTiles { on = n % 2 == 0 }
            else if n - calibrationTiles < data.count { on = data[n - calibrationTiles] }
            else { on = filler.next() & 1 == 1 }  // spare tiles: pattern only, keeps the frame even
            let box = CGRect(x: cell.x * tile, y: cell.y * tile, width: tile, height: tile).insetBy(dx: 1.5, dy: 1.5)
            context.setFillColor(on ? light : dark)
            context.addPath(CGPath(roundedRect: box, cornerWidth: 3, cornerHeight: 3, transform: nil))
            context.fillPath()
        }
        // A thin gold line between the mosaic and the painting.
        context.setStrokeColor(CGColor(red: 0.85, green: 0.70, blue: 0.40, alpha: 1))
        context.setLineWidth(3)
        context.stroke(inner.insetBy(dx: -1.5, dy: -1.5))
        context.restoreGState()
    }

    static func sceneSeed(_ phrase: Phrase) -> UInt64 {
        let digest = SHA256.hash(data: Data("DLChat/v1/scene \(phrase.text)".utf8))
        return digest.prefix(8).reduce(0) { $0 << 8 | UInt64($1) }
    }
}

/// Small deterministic generator, so a group's scene is the same on every phone.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }
}
