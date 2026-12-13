import CryptoKit
import Foundation
import Sesame

// Only used in the account-free simulator. No HTTP, disk access or shared signing keys.
// In a distributed app Sésame holds the signing key. Never ship this fixture with a paid app.
enum Mac: String, CaseIterable, Identifiable, Sendable {
    case book = "MacBook", desktop = "iMac", replacement = "Mac mini"
    var id: String { rawValue }
}

actor Simulator {
    static let key = "DEMO-PALETTE"
    static let product = "prod_palette_demo"
    static let origin = URL(string: "https://palette.invalid")!
    private let signer = Curve25519.Signing.PrivateKey()
    private var seats: Set<Mac> = []
    private let stores = Dictionary(uniqueKeysWithValues: Mac.allCases.map { ($0, MemoryStore()) })
    private(set) var now = Date()
    private(set) var validations = 0

    var active: [Mac] { Mac.allCases.filter(seats.contains) }
    func release(_ mac: Mac) { seats.remove(mac) }
    func advance(days: Int) { now.addTimeInterval(TimeInterval(days) * 86_400) }

    // Rebuilding a client reuses this Mac's saved token, like a relaunch.
    func client(_ mac: Mac, offline: Bool = false) -> Sesame {
        Sesame(
            productID: Self.product, publicKey: "pk_test_simulator",
            verificationKeys: ["demo": signer.publicKey.rawRepresentation.urlSafe],
            apiURL: Self.origin, allowTestLicenses: true,
            store: stores[mac], transport: Loopback(server: self, mac: mac, offline: offline),
            now: { [now] in now }, hardwareID: mac.rawValue
        )
    }

    private struct Loopback: SesameTransport {
        let server: Simulator
        let mac: Mac
        let offline: Bool

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            guard !offline else { throw URLError(.notConnectedToInternet) }
            return try await server.reply(request, mac: mac)
        }
    }

    private func reply(_ request: URLRequest, mac: Mac) throws -> (Data, HTTPURLResponse) {
        guard let url = request.url, let data = request.httpBody,
              let fields = try JSONSerialization.jsonObject(with: data) as? [String: String],
              let fingerprint = fields["fingerprint"] else { throw URLError(.badServerResponse) }
        func response(_ status: Int, _ body: [String: String]) throws -> (Data, HTTPURLResponse) {
            let http = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (try JSONSerialization.data(withJSONObject: body), http)
        }
        switch url.path {
        case "/v1/public/activate":
            guard fields["key"] == Self.key else { return try response(404, ["code": "license_not_found"]) }
            guard seats.contains(mac) || seats.count < 2 else {
                return try response(403, ["code": "too_many_machines"])
            }
            seats.insert(mac)
        case "/v1/public/validate":
            validations += 1
            guard seats.contains(mac) else { return try response(403, ["code": "machine_deactivated"]) }
        case "/v1/public/deactivate":
            release(mac)
            return try response(200, [:])
        default:
            throw URLError(.unsupportedURL)
        }
        let issued = Int(now.timeIntervalSince1970)
        let header = ["alg": "EdDSA", "typ": "sesame-license+jwt", "kid": "demo"]
        let claims: [String: Any] = [
            "iss": Self.origin.absoluteString, "sub": "lic_palette_demo",
            "aud": Self.product, "prd": Self.product, "mch": fingerprint,
            "mode": "test", "status": "active", "ent": ["export"],
            "iat": issued, "exp": issued + 14 * 86_400
        ]
        let parts = try [JSONSerialization.data(withJSONObject: header).urlSafe,
                         JSONSerialization.data(withJSONObject: claims).urlSafe]
        let payload = parts.joined(separator: ".")
        let signature = try signer.signature(for: Data(payload.utf8))
        return try response(200, ["token": payload + "." + signature.urlSafe])
    }
}

private extension Data {
    var urlSafe: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
