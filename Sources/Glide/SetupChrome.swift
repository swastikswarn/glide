import AppKit
import AVFoundation
import Combine
import SwiftUI

enum MacPermissions {
    static var microphone: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var accessibility: Bool { AXIsProcessTrusted() }
    static var screen: Bool { CGPreflightScreenCaptureAccess() }
    static var missingCount: Int { [microphone, accessibility, screen].filter { !$0 }.count }
    static var allGranted: Bool { missingCount == 0 }

    static func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        } else {
            openPane("Privacy_Microphone")
        }
    }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { openPane("Privacy_Accessibility") }
    }

    static func requestScreen() {
        if !CGRequestScreenCaptureAccess() { openPane("Privacy_ScreenCapture") }
    }

    static func openPane(_ pane: String) {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)",
            "x-apple.systempreferences:com.apple.preference.security?\(pane)",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) { return }
        }
    }

    static func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    /// Clears Glide's privacy records so macOS can bind them to this signed copy.
    /// A leftover grant from an older signature still looks on in System Settings,
    /// but this process cannot read the screen, hear the mic, or control other apps.
    static func resetGrants() {
        guard let bundle = Bundle.main.bundleIdentifier else { return }
        for service in ["Microphone", "Accessibility", "ScreenCapture", "SpeechRecognition"] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            process.arguments = ["reset", service, bundle]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
            process.waitUntilExit()
        }
    }
}

@MainActor
final class SetupSheet {
    private var window: NSWindow?

    func show<V: View>(_ view: V) {
        close()
        let host = NSHostingController(rootView: view)
        host.safeAreaRegions = []
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = "Glide"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
        window = nil
    }
}

private struct SetupPage<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92)
            Text(title).font(.system(size: 23, weight: .bold)).padding(.top, 12)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 5)
            content.padding(.top, 24)
        }
        .padding(.horizontal, 34)
        .padding(.top, 44)
        .padding(.bottom, 26)
        .frame(width: 420)
        .background {
            ZStack(alignment: .top) {
                Color(nsColor: .windowBackgroundColor)
                Ellipse().fill(Look.wash).frame(width: 380, height: 190).blur(radius: 80).opacity(0.38).offset(y: -70)
            }
            .clipped()
        }
    }
}

private struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LinearGradient(colors: [Look.blue, Look.violet], startPoint: .leading, endPoint: .trailing)))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(enabled ? 1 : 0.4)
    }
}

struct APIKeyForm: View {
    var initialError: String?
    let onSaved: () -> Void

    @State private var key = ""
    @State private var error: String?
    @State private var checking = false
    @FocusState private var focused: Bool

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        SetupPage(title: "Meet Glide", subtitle: "Talk to your computer and it does the work.\nConnect your Gemini API key to begin.") {
            VStack(spacing: 12) {
                HStack(spacing: 9) {
                    Image(systemName: "key.fill").foregroundStyle(.secondary)
                    SecureField("Paste your Gemini API key", text: $key)
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onSubmit(save)
                    if key.isEmpty {
                        Button("Paste") { key = NSPasteboard.general.string(forType: .string) ?? "" }
                            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.blue)
                    }
                }
                .font(.system(size: 13))
                .padding(.horizontal, 13)
                .frame(height: 42)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    shape.fill(.background).overlay(shape.strokeBorder(focused ? AnyShapeStyle(Look.blue) : AnyShapeStyle(.primary.opacity(0.13)), lineWidth: focused ? 1.5 : 1))
                }
                if let message = error ?? initialError {
                    Label(message, systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 12)).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                Button(action: save) {
                    if checking { ProgressView().controlSize(.small).tint(.white) } else { Text("Continue") }
                }
                .buttonStyle(PrimaryButton())
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty || checking)
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.system(size: 9))
                    Text("Kept in your Keychain.")
                    Link("Get a key", destination: URL(string: "https://aistudio.google.com/apikey")!).foregroundStyle(Look.blue)
                }
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)
            }
        }
        .onAppear { focused = true }
    }

    private func save() {
        guard !trimmed.isEmpty, !checking else { return }
        checking = true
        error = nil
        let candidate = trimmed
        Task {
            let problem = await GeminiSocket.checkKey(candidate)
            checking = false
            if let problem {
                error = problem
            } else if Preferences.saveAPIKey(candidate) {
                onSaved()
            } else {
                error = "Couldn't save the key to the Keychain."
            }
        }
    }
}

struct PermissionsForm: View {
    let onGranted: () -> Void
    @State private var microphone = MacPermissions.microphone
    @State private var accessibility = MacPermissions.accessibility
    @State private var screen = MacPermissions.screen
    @State private var asked = false
    @State private var done = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        SetupPage(title: "Three quick permissions", subtitle: "Glide needs to hear you, see the screen\nand use the mouse and keyboard.") {
            VStack(spacing: 10) {
                row("mic.fill", "Microphone", "Hears what you ask for", .green, microphone) {
                    asked = true
                    MacPermissions.requestMicrophone()
                }
                row("cursorarrow.click.2", "Accessibility", "Clicks, types and scrolls", Look.blue, accessibility) {
                    asked = true
                    MacPermissions.requestAccessibility()
                }
                row("rectangle.inset.filled.on.rectangle", "Screen Recording", "Sees what you're talking about", Look.violet, screen) {
                    asked = true
                    MacPermissions.requestScreen()
                }
                if !screen {
                    Button("Turned on Screen Recording? Relaunch to finish", action: AppDelegate.relaunch)
                        .buttonStyle(PrimaryButton()).padding(.top, 6)
                }
                if !(microphone && accessibility && screen) {
                    Text("If a switch is already on, macOS is still holding an older Glide approval. Turn Glide off and on. If Glide still cannot hear, see, or control the Mac, repair the approval and allow it again.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    Button("Repair stuck permissions") {
                        MacPermissions.resetGrants()
                        AppDelegate.relaunch()
                    }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                    Button("Show this Glide in Finder", action: MacPermissions.revealApp)
                        .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.blue)
                }
            }
        }
        .animation(.spring(duration: 0.35), value: [microphone, accessibility, screen, asked])
        .onReceive(timer) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() {
        microphone = MacPermissions.microphone
        accessibility = MacPermissions.accessibility
        screen = MacPermissions.screen
        if microphone && accessibility && screen && !done {
            done = true
            onGranted()
        }
    }

    private func row(_ icon: String, _ title: String, _ reason: String, _ tint: Color, _ granted: Bool, _ request: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.gradient))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(reason).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.green)
            } else {
                Button("Allow", action: request)
                    .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 13).padding(.vertical, 6)
                    .background(Capsule().fill(.primary.opacity(0.09)))
            }
        }
        .padding(11)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(.primary.opacity(0.045)).overlay(shape.strokeBorder(.primary.opacity(0.08)))
        }
    }
}
