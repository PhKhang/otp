import Foundation
import CryptoKit

struct Account {
    var label: String
    var issuer: String
    var secret: String
    var digits = 6
    var period = 30
    var algorithm = "SHA1"

    init?(uri: String) {
        guard let c = URLComponents(string: uri.trimmingCharacters(in: .whitespaces)),
              c.scheme?.lowercased() == "otpauth", c.host?.lowercased() == "totp" else { return nil }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") },
                           uniquingKeysWith: { first, _ in first })
        let s = (q["secret"] ?? "").uppercased().filter { !"= -".contains($0) }
        guard !s.isEmpty, Base32.decode(s) != nil else { return nil }
        secret = s
        issuer = q["issuer"] ?? ""
        label = String(c.path.dropFirst())
        if label.isEmpty { label = issuer.isEmpty ? "Unnamed" : issuer }
        digits = Int(q["digits"] ?? "") ?? 6
        period = Int(q["period"] ?? "") ?? 30
        algorithm = (q["algorithm"] ?? "SHA1").uppercased()
        guard (6...8).contains(digits), (1...300).contains(period),
              ["SHA1", "SHA256", "SHA512"].contains(algorithm) else { return nil }
    }

    var uri: String {
        var c = URLComponents()
        c.scheme = "otpauth"
        c.host = "totp"
        c.path = "/" + label
        var items = [URLQueryItem(name: "secret", value: secret)]
        if !issuer.isEmpty { items.append(.init(name: "issuer", value: issuer)) }
        items += [.init(name: "algorithm", value: algorithm),
                  .init(name: "digits", value: String(digits)),
                  .init(name: "period", value: String(period))]
        c.queryItems = items
        return c.string ?? ""
    }

    func code(at date: Date = Date()) -> String {
        let key = SymmetricKey(data: Base32.decode(secret) ?? Data())
        let msg = withUnsafeBytes(of: UInt64(date.timeIntervalSince1970 / Double(period)).bigEndian) { Data($0) }
        let mac: [UInt8]
        switch algorithm {
        case "SHA256": mac = Array(HMAC<SHA256>.authenticationCode(for: msg, using: key))
        case "SHA512": mac = Array(HMAC<SHA512>.authenticationCode(for: msg, using: key))
        default: mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: msg, using: key))
        }
        let o = Int(mac[mac.count - 1] & 0x0f)
        let bin = UInt32(mac[o] & 0x7f) << 24 | UInt32(mac[o + 1]) << 16 | UInt32(mac[o + 2]) << 8 | UInt32(mac[o + 3])
        var mod: UInt32 = 1
        for _ in 0..<digits { mod *= 10 }
        let n = String(bin % mod)
        return String(repeating: "0", count: digits - n.count) + n
    }

    func secondsLeft(at date: Date = Date()) -> Int {
        period - Int(date.timeIntervalSince1970) % period
    }
}

enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func decode(_ s: String) -> Data? {
        var out = Data(), buffer = 0, bits = 0
        for ch in s {
            guard let v = alphabet.firstIndex(of: ch) else { return nil }
            buffer = (buffer << 5) | v
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> bits) & 0xff))
                buffer &= (1 << bits) - 1
            }
        }
        return out
    }
}
