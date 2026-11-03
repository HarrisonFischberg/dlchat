import CommonCrypto
import CryptoKit
import Foundation
import Observation

/// App PIN and duress PIN. Both are stored as a salted PBKDF2 hash in the Keychain, next to the
/// secrets they guard, so a wipe removes them too. Wrong guesses are counted in the Keychain and
/// delay the next try, so a kill and relaunch does not reset the delay.
///
/// Typing the duress PIN wipes everything through `wipe` and then reports `.unlocked`, exactly as a
/// correct PIN does, so the screen cannot tell the two apart.
@MainActor
@Observable
final class AppLock {
    enum Entry: Equatable {
        case unlocked
        case wrong(failures: Int)
        /// Too many wrong tries: the PIN is not checked until this many seconds have passed.
        case waiting(seconds: Int)
    }

    enum SetupProblem: Equatable {
        case notDigits
        case tooShort
        case sameAsPIN
        case needsPIN

        var message: String {
            switch self {
            case .notDigits: return "Use digits only."
            case .tooShort: return "Use at least \(AppLock.minimumLength) digits."
            case .sameAsPIN: return "The duress PIN must differ from the PIN."
            case .needsPIN: return "Set a PIN first."
            }
        }
    }

    nonisolated static let minimumLength = 6

    private(set) var isLocked: Bool
    private(set) var hasPIN: Bool
    private(set) var hasDuressPIN: Bool

    @ObservationIgnored private let vault: Vault
    @ObservationIgnored private let rounds: UInt32
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let wipe: () -> Void
    @ObservationIgnored private let readSecret: (String) throws -> Data?
    /// True when the Keychain could not be read at start (for example, launched while the phone is locked). The app stays locked until a read works.
    private var unreadable = false

    private static let pinAccount = "lock.pin"
    private static let duressAccount = "lock.duress"
    private static let failureAccount = "lock.failures"

    private struct Failures: Codable {
        var count = 0
        var until: Date?
    }

    /// `rounds` is lowered by tests only; `wipe` erases everything and resets the screens.
    init(
        vault: Vault, rounds: UInt32 = 200_000, now: @escaping () -> Date = Date.init, wipe: @escaping () -> Void,
        readSecret: ((String) throws -> Data?)? = nil
    ) {
        self.vault = vault
        self.rounds = rounds
        self.now = now
        self.wipe = wipe
        let read = readSecret ?? { try vault.secret(account: $0) }
        self.readSecret = read
        // A read error is not "no PIN": fail closed so an unreadable Keychain cannot open the app.
        let pin = Self.present(Self.pinAccount, read)
        hasPIN = pin ?? true
        isLocked = pin ?? true
        unreadable = pin == nil
        hasDuressPIN = Self.present(Self.duressAccount, read) ?? false
    }

    /// nil means the Keychain could not be read.
    private static func present(_ account: String, _ read: (String) throws -> Data?) -> Bool? {
        do { return try read(account) != nil } catch { return nil }
    }

    private func refreshIfUnreadable() {
        guard unreadable, let pin = Self.present(Self.pinAccount, readSecret) else { return }
        unreadable = false
        hasPIN = pin
        hasDuressPIN = Self.present(Self.duressAccount, readSecret) ?? false
        if !pin { isLocked = false }
    }

    // MARK: Delay

    /// Free tries first, then 30 seconds doubling each time, capped at an hour.
    static func delay(afterFailures count: Int) -> TimeInterval {
        guard count >= 3 else { return 0 }
        return min(30 * pow(2, Double(count - 3)), 3600)
    }

    // MARK: Unlock

    /// Locks again when the app goes to the background. Does nothing without a PIN.
    func lock() {
        if hasPIN { isLocked = true }
    }

    func enter(_ pin: String) -> Entry {
        refreshIfUnreadable()
        if unreadable { return .waiting(seconds: 5) }
        var failures = loadFailures()
        if let until = failures.until, until > now() {
            return .waiting(seconds: Int(until.timeIntervalSince(now()).rounded(.up)))
        }
        // The duress PIN is checked first and both hashes are always computed, so timing does not tell them apart.
        let duress = matches(pin, account: Self.duressAccount)
        let real = matches(pin, account: Self.pinAccount)
        if duress {
            wipe()
            hasPIN = false
            hasDuressPIN = false
            isLocked = false
            return .unlocked
        }
        if real {
            try? vault.removeSecret(account: Self.failureAccount)
            isLocked = false
            return .unlocked
        }
        failures.count += 1
        let wait = Self.delay(afterFailures: failures.count)
        failures.until = wait > 0 ? now().addingTimeInterval(wait) : nil
        saveFailures(failures)
        return wait > 0 ? .waiting(seconds: Int(wait)) : .wrong(failures: failures.count)
    }

    // MARK: Setup

    func setPIN(_ pin: String) -> SetupProblem? {
        if let problem = Self.check(pin) { return problem }
        if matches(pin, account: Self.duressAccount) { return .sameAsPIN }
        guard store(pin, account: Self.pinAccount) else { return .tooShort }
        hasPIN = true
        return nil
    }

    func setDuressPIN(_ pin: String) -> SetupProblem? {
        guard hasPIN else { return .needsPIN }
        if let problem = Self.check(pin) { return problem }
        if matches(pin, account: Self.pinAccount) { return .sameAsPIN }
        guard store(pin, account: Self.duressAccount) else { return .tooShort }
        hasDuressPIN = true
        return nil
    }

    /// Removes the PIN and the duress PIN. The person is already past the lock screen.
    func removePINs() {
        for account in [Self.pinAccount, Self.duressAccount, Self.failureAccount] {
            try? vault.removeSecret(account: account)
        }
        hasPIN = false
        hasDuressPIN = false
        isLocked = false
    }

    private static func check(_ pin: String) -> SetupProblem? {
        if !pin.allSatisfy({ $0.isASCII && $0.isNumber }) { return .notDigits }
        if pin.count < minimumLength { return .tooShort }
        return nil
    }

    // MARK: Hashing

    private func store(_ pin: String, account: String) -> Bool {
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard status == errSecSuccess else { return false }
        do {
            try vault.setSecret(salt + hash(pin, salt: salt), account: account)
            return true
        } catch {
            return false
        }
    }

    private func matches(_ pin: String, account: String) -> Bool {
        // Always hash, even with nothing stored, so the time taken does not say whether a duress PIN exists.
        let stored = (try? readSecret(account)) ?? nil
        let blob = stored.flatMap { $0.count == 48 ? $0 : nil } ?? Data(count: 48)
        let salt = blob.prefix(16)
        let expected = Data(blob.suffix(32))
        let actual = hash(pin, salt: Data(salt))
        var difference: UInt8 = stored == nil ? 1 : 0
        for (a, b) in zip(actual, expected) { difference |= a ^ b }
        return difference == 0
    }

    private func hash(_ pin: String, salt: Data) -> Data {
        let password = Array(pin.utf8)
        var out = Data(count: 32)
        let status = out.withUnsafeMutableBytes { outBytes in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), password.map { Int8(bitPattern: $0) }, password.count,
                    saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                    outBytes.bindMemory(to: UInt8.self).baseAddress, 32)
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return out
    }

    // MARK: Failure count

    private func loadFailures() -> Failures {
        guard let data = (try? readSecret(Self.failureAccount)) ?? nil else { return Failures() }
        return (try? JSONDecoder().decode(Failures.self, from: data)) ?? Failures()
    }

    private func saveFailures(_ failures: Failures) {
        if let data = try? JSONEncoder().encode(failures) { try? vault.setSecret(data, account: Self.failureAccount) }
    }
}
