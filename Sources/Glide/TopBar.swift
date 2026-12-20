import AppKit
import SwiftUI

@MainActor
final class TopBar {
    private var panel: NSPanel?

    func show(session: SessionController, type: @escaping () -> Void, connect: @escaping () -> Void) {
        if panel == nil {
            let view = TopBarView(session: session, type: type, connect: connect)
            let host = NSHostingView(rootView: view)
            let size = CGSize(width: 420, height: 64)
            host.frame = CGRect(origin: .zero, size: size)
            let panel = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.contentView = host
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            self.panel = panel
        }
        position()
        panel?.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func position() {
        guard let panel, let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - size.height - 10))
    }
}

struct TopBarView: View {
    @ObservedObject var session: SessionController
    let type: () -> Void
    let connect: () -> Void

    private var micOn: Bool { session.onCall && !session.micMuted }

    private var status: String {
        switch session.phase {
        case .live: session.micMuted ? "Mic off" : "Listening"
        case .connecting: "Connecting…"
        case .failed(let message): message
        case .hungUp, .idle: "Disconnected"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(session.phase == .live && !session.micMuted ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(status)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: toggleMic) {
                Image(systemName: micOn ? "mic.fill" : "mic.slash.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(micOn ? Color.white : Color.white.opacity(0.7))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(micOn ? Look.blue : Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .help(micOn ? "Turn the mic off" : "Turn the mic on and talk")

            Button(action: type) {
                Image(systemName: "keyboard")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .help("Type a request")

            Button(action: toggleCall) {
                Text(session.onCall ? "Stop" : "Start")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(session.onCall ? Color.red.opacity(0.85) : Look.blue))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(width: 420, height: 52)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.78))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        )
        .padding(6)
    }

    private func toggleMic() {
        if !session.onCall {
            connect()
            return
        }
        session.setMicMuted(!session.micMuted)
    }

    private func toggleCall() {
        if session.onCall { session.hangUp() } else { connect() }
    }
}
