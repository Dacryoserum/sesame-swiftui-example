# License keys in a SwiftUI macOS app

**Palette** is a working Mac app with a free color picker and a paid CSS export. It uses the [Sésame Swift SDK](https://github.com/Dacryoserum/sesame-swift) to activate a license key, verify access offline and free a device. You can try the two-Mac limit and replace a broken Mac on a single computer.

| When the third Mac tries to activate | After releasing the old Mac |
| --- | --- |
| ![Mac mini is blocked because two Macs already have seats](Images/limit.png) | ![Mac mini is active and the Copy CSS button is enabled](Images/activated.png) |

## Run on your Mac

You need macOS 14 or later and Swift 6. Xcode or the Command Line Tools work. The first build downloads the SDK. No account, payment provider or API key is needed for the simulator.

```sh
git clone https://github.com/Dacryoserum/sesame-swiftui-example.git
cd sesame-swiftui-example
swift run Palette
```

You can also open `Package.swift` in Xcode and run the Palette scheme on My Mac.

1. Click a swatch to copy its hex code. **Copy CSS** starts locked.
2. On **MacBook**, click **Activate** with the prefilled `DEMO-PALETTE` key. Copy the palette as CSS, then switch the MacBook **Offline**.
3. Switch to **iMac** and activate it. Try **Mac mini** with the same key. Both seats are taken.
4. In the simulated customer portal, release **MacBook**. Retry on **Mac mini**. The iMac and Mac mini now have seats.
5. Switch back to **MacBook**. It still works offline. Click **+1 day**, then turn **Offline** off. The refreshed status tells you the Mac was removed.

Try step 5 again after restarting and repeating the setup, this time using **+14 days** while offline. The old Mac asks to reconnect. The lifetime license still exists, but the signed proof on that Mac has reached its offline deadline.

The simulator runs entirely in memory. All three Macs share a clock and each has a separate token store and network switch. **Release** changes the simulated server's records. **Deactivate** also clears the token on the current Mac. Quit and reopen to reset the simulation.

## Use a real test license without Stripe

1. In the [dashboard](https://app.sesamekeys.dev/), select **test** mode. Create a macOS product, set a two-device limit and leave the price blank.
2. Create a license for your own email address. Save the `TEST-…` key. Copy the product ID and the publishable key from the integration guide.
3. Run this in the repository with your own public values. Use the default Debug build.

```sh
SESAME_PRODUCT=prod_REPLACE_ME SESAME_PK=pk_test_REPLACE_ME swift run Palette
```

The simulator controls disappear. Enter the test license in the app, activate online, quit, disconnect and relaunch with the same settings. The SDK reads the token from the Keychain. Use **Deactivate** while online to free this Mac at the end of the test.

To show **Manage Macs**, also set `SESAME_PORTAL_URL` to your public test portal URL, e.g. `https://app.sesamekeys.dev/portal/YOUR_ORG?mode=test`. Never use a sign-in link or a secret `sk_…` key in the app. You can also send yourself a portal link from the dashboard's Customers page.

## Where to start in the code

- [Licensing.swift](Sources/Palette/Licensing.swift) creates the hosted client once. It calls `activate(key:)`, `status()` and `deactivate()`, and handles a full license separately from a network failure.
- [Palette.swift](Sources/Palette/Palette.swift) gates CSS export with the verified license status. The sample grants access to any valid license or trial for this product. If you have tiers, check the signed entitlements as well.
- [Simulator.swift](Sources/Palette/Simulator.swift) replaces HTTP with an in-memory test fixture. It generates an ephemeral Ed25519 key pair, signs demo tokens and sends them through the real SDK verifier. Keep this file and the simulated hardware IDs out of your shipping app.
- [PaletteTests.swift](Tests/PaletteTests/PaletteTests.swift) covers device replacement, offline expiry, retries, configuration and CSS. Run `./test.sh` without any credentials.

The hosted example lets the SDK fetch public verification keys on first activation. For a production build, embed your product's verification keys and use its live publishable configuration. This sample accepts hosted test settings only. The SDK checks whether a refresh is due when you call `status()`. Its default interval is 24 hours. Palette checks on launch, on returning to the hosted app and when you click **Check again**.

[SwiftUI integration guide](https://sesamekeys.dev/en/guides/license-keys-macos-swiftui-app) · [Offline verification](https://sesamekeys.dev/en/guides/offline-license-verification) · [Why the third Mac can still unlock](https://dev.to/dacryoserum/what-happens-to-a-two-mac-license-when-one-mac-dies-4n7o) · [MIT license](LICENSE)
