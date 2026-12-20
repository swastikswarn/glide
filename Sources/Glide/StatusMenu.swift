import AppKit
import SwiftUI

struct GlassPane: NSViewRepresentable {
    var cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView {
        if let type = NSClassFromString("NSGlassEffectView") as? NSView.Type {
            let glass = type.init(frame: .zero)
            glass.setValue(cornerRadius, forKey: "cornerRadius")
            return glass
        }
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = cornerRadius
        blur.layer?.cornerCurve = .continuous
        blur.layer?.masksToBounds = true
        return blur
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

@MainActor
final class StatusMenu {
    private final class Window: NSPanel {
        var onClose: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onClose?() }
    }

    private static let margin: CGFloat = 24
    private var window: Window?
    private var outsideClicks: Any?
    var isOpen: Bool { window != nil }

    func open<V: View>(_ view: V, below button: NSStatusBarButton) {
        close()
        guard let anchor = button.window?.frame, let screen = button.window?.screen ?? NSScreen.main else { return }
        let host = NSHostingView(rootView: view.fixedSize().padding(Self.margin).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        let width = host.fittingSize.width, visible = screen.visibleFrame
        host.sizingOptions = []
        let x = min(max(anchor.midX - width / 2, visible.minX + 8 - Self.margin), visible.maxX - width - 8 + Self.margin)
        let top = anchor.minY > visible.midY ? min(anchor.minY, screen.frame.maxY) : visible.maxY
        let height = min(640, top - visible.minY)
        let window = Window(contentRect: CGRect(x: x, y: top - height - 6 + Self.margin, width: width, height: height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = host
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onClose = { [weak self] in self?.close() }
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        window.animator().alphaValue = 1
        self.window = window
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        window?.orderOut(nil)
        window = nil
    }
}

private struct PanelSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? AnyShapeStyle(Look.blue) : AnyShapeStyle(.primary.opacity(0.18)))
                .frame(width: 38, height: 22)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1.5, y: 1).padding(2)
                }
                .animation(.spring(duration: 0.22), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct StatusMenuView: View {
    private static let drawerTime = 0.22
    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    @ObservedObject var session: SessionController
    let changeKey: () -> Void
    let fixPermissions: () -> Void
    let connect: () -> Void
    let type: () -> Void

    @State private var speaks = Preferences.speaksReplies
    @State private var voice = Preferences.voice
    @State private var showsVoices = false
    @State private var wakeWord = Preferences.listensForName
    private let wakeDenied = WakePhrase.denied
    private let missingPermissions = MacPermissions.missingCount
    private let hasKey = Preferences.apiKey != nil

    var body: some View {
        VStack(spacing: 10) {
            header
            card {
                row("bubble.left.fill", "Replies", nil, tint: Look.blue, on: true) { replyPicker }
                if speaks { voiceDrawer }
                divider
                row("waveform", "“Hey \(WakePhrase.name)”", wakeDetail, tint: .green, on: wakeWord && !wakeDenied) {
                    Toggle("Wake word", isOn: $wakeWord)
                }
                .geometryGroup()
            }
            card {
                link("key.fill", "Gemini API key", hasKey ? "Change" : "Add", tint: Look.violet, warn: !hasKey, action: changeKey)
                if missingPermissions > 0 {
                    divider
                    link("lock.shield.fill", "Permissions", "\(missingPermissions) missing", tint: .red, warn: true, action: fixPermissions)
                }
            }
            footer
        }
        .toggleStyle(PanelSwitch())
        .controlSize(.small)
        .labelsHidden()
        .padding(12)
        .frame(width: 304)
        .background(GlassPane(cornerRadius: 24))
        .background {
            Self.shape.fill(.black)
                .shadow(color: .black.opacity(0.28), radius: 11, y: 5)
                .mask(Rectangle().padding(-40).overlay(Self.shape.blendMode(.destinationOut)).compositingGroup())
        }
        .onChange(of: speaks) { Preferences.speaksReplies = speaks; session.voiceOutputChanged() }
        .onChange(of: voice) { Preferences.voice = voice; session.voiceChanged() }
        .onChange(of: wakeWord) {
            Preferences.listensForName = wakeWord
            if wakeWord, wakeDenied { MacPermissions.openPane("Privacy_SpeechRecognition") }
            session.wakeSettingChanged()
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("Glide").font(.system(size: 15, weight: .semibold))
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Circle().fill(status.color).frame(width: 7, height: 7)
                    Text(status.text).font(.system(size: 12)).foregroundStyle(.secondary)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            callButton
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private var status: (text: String, color: Color) {
        if !hasKey { return ("Add your Gemini key", .orange) }
        switch session.phase {
        case .idle: return (missingPermissions > 0 ? "Needs permissions" : "Disconnected", .orange)
        case .hungUp: return (wakeWord && !wakeDenied ? "Say “Hey \(WakePhrase.name)”" : "Disconnected", .gray)
        case .connecting: return ("Connecting…", .orange)
        case .live: return (session.micMuted ? "Connected, mic off" : "Connected", .green)
        case .failed(let message): return (message, .red)
        }
    }

    private var callButton: some View {
        let onCall = session.phase == .live || session.phase == .connecting
        return Button { onCall ? session.hangUp() : connect() } label: {
            Text(onCall ? "Disconnect" : "Connect")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(onCall ? Color.red : .white)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(onCall ? AnyShapeStyle(.primary.opacity(0.08)) : AnyShapeStyle(Look.blue)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var wakeDetail: String {
        wakeWord && wakeDenied ? "Allow Speech Recognition" : "Keeps the mic on"
    }

    private var replyPicker: some View {
        HStack(spacing: 0) {
            segment("Voice", value: true)
            segment("Text", value: false)
        }
        .padding(2)
        .background(Capsule().fill(.primary.opacity(0.09)))
    }

    private func segment(_ title: String, value: Bool) -> some View {
        let selected = speaks == value
        return Button { withAnimation(.easeOut(duration: Self.drawerTime)) { speaks = value } } label: {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? .white : .secondary)
                .frame(width: 50, height: 22)
                .background(Capsule().fill(selected ? AnyShapeStyle(Look.blue) : AnyShapeStyle(.clear)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var voiceDrawer: some View {
        VStack(spacing: 0) {
            DrawerLine { withAnimation(.easeOut(duration: Self.drawerTime)) { showsVoices.toggle() } } label: {
                Text("Voice")
                Spacer()
                Text(voice.title).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(showsVoices ? 90 : 0))
            }
            VStack(spacing: 0) {
                ForEach(SpokenVoice.allCases, id: \.self) { option in
                    DrawerLine { voice = option } label: {
                        Text(option.title)
                        Text(option.character).font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        if option == voice {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.blue)
                        }
                    }
                    .accessibilityAddTraits(option == voice ? .isSelected : [])
                }
            }
            .frame(height: showsVoices ? nil : 0, alignment: .top)
            .clipped()
            .opacity(showsVoices ? 1 : 0)
            .allowsHitTesting(showsVoices)
            .accessibilityHidden(!showsVoices)
        }
        .padding(.bottom, 6)
    }

    private var footer: some View {
        HStack(spacing: 5) {
            keyCap("esc")
            Text("stops").font(.system(size: 11)).padding(.trailing, 6)
            Button(action: type) {
                HStack(spacing: 5) {
                    keyCap(ShortcutKey.label)
                    Text("types").font(.system(size: 11))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Type to \(WakePhrase.name) instead of talking")
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).keyboardShortcut("q")
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.bottom, 1)
    }

    private func keyCap(_ key: String) -> some View {
        Text(key).font(.system(size: 10, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(0.09)))
    }

    private var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
    private var divider: some View { Divider().opacity(0.6).padding(.leading, 49) }

    private func card<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        VStack(spacing: 0, content: content).background(cardShape.fill(.primary.opacity(0.055)))
    }

    private func row<V: View>(_ icon: String, _ title: String, _ detail: String?, tint: Color, on: Bool, @ViewBuilder _ control: () -> V) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? .white : .secondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(on ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.primary.opacity(0.1))))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            control()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
    }

    private func link(_ icon: String, _ title: String, _ value: String, tint: Color, warn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            row(icon, title, nil, tint: tint, on: true) {
                HStack(spacing: 4) {
                    Text(value).font(.system(size: 12)).foregroundStyle(warn ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DrawerLine<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) { label }
                .font(.system(size: 13))
                .padding(.horizontal, 7)
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.primary.opacity(hovered ? 0.08 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 42)
        .padding(.trailing, 4)
        .onHover { hovered = $0 }
    }
}
