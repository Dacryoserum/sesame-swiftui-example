import AppKit
import SwiftUI
import Sesame

@main
struct PaletteApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        Window("Palette", id: "palette") {
            RootView()
        }
        .windowResizability(.contentSize)
    }
}

// Let a SwiftPM executable behave like a regular Mac app when launched from Terminal.
final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct RootView: View {
    @State private var licensing: Licensing?

    init() {
        do {
            let hosted = try Hosted(environment: ProcessInfo.processInfo.environment)
            _licensing = State(initialValue: Licensing(hosted: hosted))
        } catch {
            _licensing = State(initialValue: nil)
        }
    }

    var body: some View {
        if let licensing {
            Workspace(license: licensing)
        } else {
            ContentUnavailableView("Check your test settings", systemImage: "gearshape",
                description: Text("Use a Debug build with SESAME_PRODUCT and SESAME_PK (pk_test_…). Check the optional test portal URL or unset the variables for simulation."))
                .frame(width: 480, height: 245)
        }
    }
}

struct Scheme {
    let name: String
    let colors: [UInt32]
    var css: String {
        let lines = colors.enumerated().map { "  --swatch-\($0.offset + 1): " + Self.hex($0.element) + ";" }
        return ([":root {"] + lines + ["}"]).joined(separator: "\n")
    }
    static func hex(_ value: UInt32) -> String { String(format: "#%06X", value) }
    static let all = [
        Scheme(name: "Lagoon", colors: [0x102F40, 0x126960, 0x49B7A2, 0xF5D391, 0xF17A57]),
        Scheme(name: "Dusk", colors: [0x2F2549, 0x67509C, 0xB593D8, 0xF1A2A8, 0xFAD9AE]),
        Scheme(name: "Canyon", colors: [0x40342D, 0x90614E, 0xC77652, 0xECAA62, 0xF1E4BE])
    ]
}

struct Workspace: View {
    @Bindable var license: Licensing
    @Environment(\.scenePhase) private var phase
    @State private var index = 0
    @State private var copied: String?
    private var scheme: Scheme { Scheme.all[index] }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Image(systemName: "swatchpalette.fill").font(.title).foregroundStyle(.teal)
                Text("Palette").font(.system(size: 24, weight: .bold, design: .rounded))
                Spacer()
                Picker("Collection", selection: $index) {
                    ForEach(Scheme.all.indices, id: \.self) { i in Text(Scheme.all[i].name).tag(i) }
                }
                .labelsHidden().frame(width: 140)
            }
            HStack(spacing: 6) {
                ForEach(scheme.colors, id: \.self) { value in
                    let hex = Scheme.hex(value)
                    Button { copy(hex, label: hex) } label: {
                        VStack(spacing: 9) {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(.sRGB, red: Double(value >> 16) / 255,
                                            green: Double((value >> 8) & 255) / 255,
                                            blue: Double(value & 255) / 255))
                                .frame(height: 106)
                            Text(hex).font(.system(.caption, design: .monospaced))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Copy " + hex).accessibilityLabel("Copy " + hex)
                }
            }
            HStack {
                Text(copied.map { "Copied " + $0 } ?? "Click any color to copy its hex code.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    if license.canExport { copy(scheme.css, label: "CSS") }
                } label: {
                    Label("Copy CSS", systemImage: license.canExport ? "doc.on.doc" : "lock")
                        .font(.headline)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .foregroundStyle(license.canExport ? Color.white : Color.secondary)
                        .background(license.canExport ? Color(.sRGB, red: 0.07, green: 0.41, blue: 0.38)
                                                    : Color.secondary.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain).disabled(!license.canExport)
            }
            Divider()
            if license.simulator != nil { controls }
            licensePanel
            if license.simulator != nil { portal }
        }
        .padding(24)
        .frame(width: 570)
        .disabled(license.busy)
        .task { if license.status == nil { await license.perform(.check) } }
        .onChange(of: phase) { _, value in
            if value == .active && license.hosted != nil { run(.check) }
        }
        .task(id: copied) {
            guard copied != nil else { return }
            do { try await Task.sleep(for: .seconds(2)); copied = nil } catch { }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Local simulator", systemImage: "desktopcomputer").font(.headline)
                Spacer()
                Text("Day \(license.days)").monospacedDigit().foregroundStyle(.secondary)
                Button("+1 day") { run(.advance(1)) }
                Button("+14 days") { run(.advance(14)) }
            }
            HStack(spacing: 18) {
                Picker("Simulated Mac", selection: Binding(get: { license.mac }, set: { run(.select($0)) })) {
                    ForEach(Mac.allCases) { mac in Text(mac.rawValue).tag(mac) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(maxWidth: .infinity)
                Toggle("Offline", isOn: Binding(
                    get: { license.disconnected.contains(license.mac) }, set: { _ in run(.toggleOffline) }
                )).toggleStyle(.switch).controlSize(.small).fixedSize()
            }
        }
    }

    private var licensePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(license.canExport ? "Palette Pro" : "Palette Free",
                      systemImage: license.canExport ? "checkmark.seal.fill" : "key")
                    .font(.headline).foregroundStyle(license.canExport ? Color.teal : Color.primary)
                if license.hosted != nil { Text("Test mode").foregroundStyle(.secondary) }
                Spacer()
                Button("Check again") { run(.check) }
                if license.canExport {
                    Button("Deactivate") { run(.deactivate) }
                }
            }
            Text(license.detail).foregroundStyle(.secondary)
            if !license.canExport {
                HStack {
                    if license.simulator != nil {
                        TextField("Demo key", text: $license.key)
                    } else {
                        SecureField("Test license key", text: $license.key)
                    }
                    Button("Activate") { run(.activate) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(license.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .controlSize(.large)
            }
            if let url = license.hosted?.portal { Link("Manage Macs", destination: url) }
            if let message = license.message { Text(message).foregroundStyle(.red).textSelection(.enabled) }
        }
        .padding(16)
        .background(.teal.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.teal.opacity(0.22)))
    }

    private var portal: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Customer portal").font(.headline)
                Spacer()
                Text("\(license.seats.count) of 2 Macs").foregroundStyle(.secondary)
            }
            Text("Release a seat even if the old Mac is offline.").foregroundStyle(.secondary)
            ForEach(license.seats) { mac in
                HStack {
                    Text(mac.rawValue)
                    Spacer()
                    Button("Release") { run(.release(mac)) }
                        .accessibilityLabel("Release " + mac.rawValue)
                }
            }
        }
    }

    private func run(_ action: Licensing.Action) { Task { await license.perform(action) } }

    private func copy(_ value: String, label: String) {
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(value, forType: .string) { copied = label }
    }
}
