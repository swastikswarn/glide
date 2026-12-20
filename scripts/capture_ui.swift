import AppKit
import SwiftUI

/// Windows.swift calls this from the live permissions screen.
enum AppDelegate {
    static func relaunch() {}
}

/// Renders the real setup windows so the website can show Glide itself.
@main
enum CaptureUI {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = CaptureDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class CaptureDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let iconPath = CommandLine.arguments.dropFirst().first ?? ""
        if let icon = NSImage(contentsOfFile: iconPath) {
            NSApp.applicationIconImage = icon
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
        Task { await run() }
    }

    private func run() async {
        let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().dropFirst().first ?? "/tmp/glide-shots")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        await shoot(APIKeyForm(onSaved: {}), name: "meet-glide", in: out)
        await shoot(PermissionsSetupShot(), name: "permissions", in: out)
        await shootHUD(in: out)
        NSApp.terminate(nil)
    }

    private func shoot<V: View>(_ view: V, name: String, in folder: URL) async {
        window?.close()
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
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(host.view.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        try? await Task.sleep(for: .milliseconds(450))
        let path = folder.appendingPathComponent("\(name).png").path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-l", "\(window.windowNumber)", path]
        try? task.run()
        task.waitUntilExit()
        window.close()
    }

    private func shootHUD(in folder: URL) async {
        window?.close()
        let host = NSHostingView(rootView: HUDListeningShot())
        let size = CGSize(width: 420, height: 64)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.isOpaque = true
        window.backgroundColor = NSColor(calibratedRed: 1, green: 0, blue: 1, alpha: 1)
        window.hasShadow = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.center()
        window.orderFrontRegardless()
        self.window = window
        try? await Task.sleep(for: .milliseconds(350))
        let path = folder.appendingPathComponent("hud-listening.png").path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-l", "\(window.windowNumber)", path]
        try? task.run()
        task.waitUntilExit()
        window.close()
    }
}

/// The live listening bar, drawn from the same controls as the app.
private struct HUDListeningShot: View {
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Color.green).frame(width: 8, height: 8)
            Text("Listening")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 4)
            Image(systemName: "mic.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Look.blue))
            Image(systemName: "keyboard")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.12)))
            Text("Stop")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(Color.red.opacity(0.85)))
        }
        .padding(.horizontal, 14)
        .frame(width: 420, height: 52)
        .background(
            Capsule()
                .fill(Color.black)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        )
        .padding(6)
    }
}

/// Same layout as the first-run permissions window, before Allow is pressed.
private struct PermissionsSetupShot: View {
    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92)
            Text("Three quick permissions").font(.system(size: 23, weight: .bold)).padding(.top, 12)
            Text("Glide needs to hear you, see the screen\nand use the mouse and keyboard.")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 5)
            VStack(spacing: 10) {
                row("mic.fill", "Microphone", "Hears what you ask for", .green)
                row("cursorarrow.click.2", "Accessibility", "Clicks, types and scrolls", Look.blue)
                row("rectangle.inset.filled.on.rectangle", "Screen Recording", "Sees what you're talking about", Look.violet)
                Text("Turned on Screen Recording? Relaunch to finish")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LinearGradient(colors: [Look.blue, Look.violet], startPoint: .leading, endPoint: .trailing)))
                    .padding(.top, 6)
                Text("If a switch is already on, macOS is still holding an older Glide approval. Turn Glide off and on. If Glide still cannot hear, see, or control the Mac, repair the approval and allow it again.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                Text("Repair stuck permissions")
                    .font(.system(size: 12, weight: .semibold))
                Text("Show this Glide in Finder")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.blue)
            }
            .padding(.top, 24)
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

    private func row(_ icon: String, _ title: String, _ reason: String, _ tint: Color) -> some View {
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
            Text("Allow")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 13).padding(.vertical, 6)
                .background(Capsule().fill(.primary.opacity(0.09)))
        }
        .padding(11)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(.primary.opacity(0.045)).overlay(shape.strokeBorder(.primary.opacity(0.08)))
        }
    }
}
