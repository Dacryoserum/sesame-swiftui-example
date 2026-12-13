import Foundation
import Observation
import Sesame

// This is the entire hosted integration. Supply public test settings at launch.
// The SDK uses the real Mac fingerprint, default HTTPS transport and Keychain.
struct Hosted {
    let client: Sesame
    let portal: URL?

    init?(environment env: [String: String]) throws {
        if env["SESAME_PRODUCT"] == nil && env["SESAME_PK"] == nil { return nil }
        guard let product = env["SESAME_PRODUCT"], product.hasPrefix("prod_"), product.count > 5,
              let pk = env["SESAME_PK"], pk.hasPrefix("pk_test_"), pk.count > 8,
              Sesame.isDebugBuild else { throw ConfigurationError.invalidSettings }
        client = Sesame(productID: product, publicKey: pk)
        if let link = env["SESAME_PORTAL_URL"] {
            guard let url = URL(string: link), url.scheme == "https",
                  url.host == "app.sesamekeys.dev", url.path.hasPrefix("/portal/"),
                  url.user == nil, url.password == nil, url.query == "mode=test" else {
                throw ConfigurationError.invalidSettings
            }
            portal = url
        } else {
            portal = nil
        }
    }

    enum ConfigurationError: Error { case invalidSettings }
}

@Observable @MainActor
final class Licensing {
    let simulator: Simulator?
    let hosted: Hosted?
    private(set) var mac = Mac.book
    private(set) var seats: [Mac] = []
    private(set) var disconnected: Set<Mac> = []
    private(set) var days = 0
    private(set) var status: Status?
    private(set) var busy = false
    private(set) var message: String?
    var key: String

    init(hosted: Hosted?) {
        self.hosted = hosted
        simulator = hosted == nil ? Simulator() : nil
        key = hosted == nil ? Simulator.key : ""
    }

    enum Action {
        case check, activate, deactivate
        case select(Mac), release(Mac), toggleOffline, advance(Int)
    }

    func perform(_ action: Action) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        let client: Sesame
        if let simulator {
            switch action {
            case .select(let next): mac = next
            case .release(let target): await simulator.release(target)
            case .toggleOffline:
                if disconnected.contains(mac) { disconnected.remove(mac) }
                else { disconnected.insert(mac) }
            case .advance(let count):
                await simulator.advance(days: count)
                days += count
            default: break
            }
            client = await simulator.client(mac, offline: disconnected.contains(mac))
        } else if let hosted {
            client = hosted.client
        } else { return }

        do {
            switch action {
            case .activate:
                try await client.activate(key: key)
                if hosted != nil { key = "" }
            case .deactivate:
                try await client.deactivate()
            default: break
            }
        } catch SesameError.api(_, "too_many_machines", _, _) {
            message = simulator == nil
                ? "Device limit reached. Release an old Mac in the customer portal and retry."
                : "Both seats are taken. Release a Mac below, then try again."
        } catch SesameError.api(_, "license_not_found", _, _) {
            message = simulator == nil ? "Check your license key." : "Use the simulator key DEMO-PALETTE."
        } catch let error as SesameError {
            message = LicenseView.Texts().error(error)
        } catch {
            message = "Could not update the license. Check your connection and retry."
        }
        status = await client.status()
        if let simulator { seats = await simulator.active }
    }

    // Only the SDK's verified state should unlock a feature.
    var canExport: Bool {
        switch status {
        case .licensed, .trial: true
        default: false
        }
    }

    var detail: String {
        switch status {
        case .licensed(let license):
            "Offline until " + license.validOfflineUntil.formatted(date: .abbreviated, time: .shortened)
        case .trial(let left, _): "Trial · \(left) days left"
        case .unlicensed(.noLicense): "Activate to export all five colors as CSS."
        case .unlicensed(.machineDeactivated): "This Mac was removed from your license."
        case .unlicensed(.offlineTooLong): "Reconnect to refresh. Your purchase hasn't expired."
        case .unlicensed(let reason): LicenseView.Texts().unlicensed(reason)
        case nil: "Checking license…"
        }
    }
}
