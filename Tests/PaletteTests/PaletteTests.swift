import Foundation
import Sesame
import Testing
@testable import Palette

@MainActor
struct PaletteTests {
    @Test func replacementDoesNotRequireTheBrokenMac() async {
        let app = Licensing(hosted: nil)
        await app.perform(.check)
        #expect(!app.canExport)
        await app.perform(.activate)
        #expect(app.canExport)
        await app.perform(.select(.desktop))
        #expect(!app.canExport)
        await app.perform(.activate)
        await app.perform(.activate)
        #expect(app.seats == [.book, .desktop])
        await app.perform(.select(.replacement))
        await app.perform(.activate)
        #expect(!app.canExport)
        #expect(app.message?.contains("Both seats") == true)
        await app.perform(.release(.book))
        await app.perform(.activate)
        #expect(app.canExport)
        #expect(app.seats == [.desktop, .replacement])
        #expect(app.message == nil)

        await app.perform(.select(.book))
        #expect(app.canExport)
        #expect(await app.simulator?.validations == 0)
        await app.perform(.advance(1))
        #expect(app.status == .unlicensed(.machineDeactivated))
        #expect(!app.canExport)
        await app.perform(.select(.desktop))
        #expect(app.canExport)
        await app.perform(.deactivate)
        #expect(!app.canExport)
        #expect(app.seats == [.replacement])
    }

    @Test func offlineTimeIsMeasuredFromTheLastRefresh() async {
        let app = Licensing(hosted: nil)
        await app.perform(.activate)
        await app.perform(.advance(1))
        #expect(await app.simulator?.validations == 1)
        await app.perform(.toggleOffline)
        await app.perform(.release(.book))
        await app.perform(.advance(13))
        #expect(app.canExport)
        await app.perform(.advance(1))
        #expect(app.status == .unlicensed(.offlineTooLong))
        #expect(!app.canExport)
        await app.perform(.toggleOffline)
        #expect(app.status == .unlicensed(.machineDeactivated))
    }

    @Test func failedActivationCanBeRetried() async {
        let app = Licensing(hosted: nil)
        app.key = "wrong"
        await app.perform(.activate)
        #expect(app.message != nil)
        #expect(app.seats.isEmpty)
        app.key = Simulator.key
        await app.perform(.toggleOffline)
        await app.perform(.activate)
        #expect(!app.canExport)
        #expect(app.seats.isEmpty)
        await app.perform(.toggleOffline)
        await app.perform(.activate)
        #expect(app.message == nil)
        #expect(app.canExport)
        await app.perform(.toggleOffline)
        await app.perform(.advance(14))
        #expect(!app.canExport)
        await app.perform(.toggleOffline)
        #expect(app.canExport)
    }

    @Test func configurationRejectsIncompleteSettingsAndSecretKeys() throws {
        #expect(try Hosted(environment: [:]) == nil)
        for key in ["sk_test_example", "pk_live_example", ""] {
            #expect(throws: Hosted.ConfigurationError.self) {
                try Hosted(environment: ["SESAME_PRODUCT": "prod_example", "SESAME_PK": key])
            }
        }
        #expect(throws: Hosted.ConfigurationError.self) {
            try Hosted(environment: ["SESAME_PK": "pk_test_example"])
        }
        #if DEBUG
        let config = ["SESAME_PRODUCT": "prod_example", "SESAME_PK": "pk_test_example"]
        #expect(try Hosted(environment: config) != nil)
        #expect(throws: Hosted.ConfigurationError.self) {
            try Hosted(environment: config.merging(["SESAME_PORTAL_URL": "https://example.org"]) { _, b in b })
        }
        #endif
    }

    @Test func paletteExportsCSS() {
        let scheme = Scheme(name: "Test", colors: [0x00aa11, 0xFFFFFF])
        #expect(scheme.css == ":root {\n  --swatch-1: #00AA11;\n  --swatch-2: #FFFFFF;\n}")
    }
}
