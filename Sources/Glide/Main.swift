import AppKit
import Combine

@main
enum Main {
    @MainActor static func main() {
        let delegate = AppDelegate()
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = SessionController()
    private let setup = SetupSheet()
    private let menu = StatusMenu()
    private let typer = TypePrompt()
    private let bar = TopBar()
    private var hotKey: ShortcutKey?
    private var statusItem: NSStatusItem?
    private var settingUp = false
    private var phaseWatcher: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.prepare()
        NSApp.mainMenu = Self.editMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuBarIcon()
        item.button?.target = self
        item.button?.action = #selector(toggleMenu)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        statusItem = item

        phaseWatcher = session.$phase.sink { [weak item] phase in item?.button?.appearsDisabled = phase != .live }

        hotKey = ShortcutKey { [weak self] in MainActor.assumeIsolated { self?.toggleTyper() } }
        session.onKeyRejected = { [weak self] reason in self?.askForKey(error: reason) }
        session.onTask = { [weak self] in self?.typer.close() }
        begin()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if session.phase == .idle { begin() } else if !menu.isOpen { toggleMenu() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { session.stop() }

    private func begin() {
        guard Preferences.apiKey != nil else { return askForKey() }
        guard MacPermissions.allGranted else { return askForPermissions() }
        setup.close()
        session.start(announce: settingUp)
        settingUp = false
        bar.show(session: session, type: { [weak self] in self?.toggleTyper() }, connect: { [weak self] in self?.begin() })
    }

    private func askForKey(error: String? = nil) {
        settingUp = true
        bar.hide()
        typer.close()
        setup.show(APIKeyForm(initialError: error) { [weak self] in self?.begin() })
    }

    private func askForPermissions() {
        settingUp = true
        bar.hide()
        setup.show(PermissionsForm { [weak self] in self?.begin() })
    }

    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    private func toggleTyper() {
        guard !typer.isOpen else { return typer.close() }
        guard Preferences.apiKey != nil, MacPermissions.allGranted else { return begin() }
        menu.close()
        session.pauseForTyping()
        typer.open(TypePromptView(session: session, connect: { [weak self] in self?.session.start() }, submit: { [weak self] text in
            self?.typer.close()
            self?.session.submit(text)
        }, toggleMic: { [weak self] in
            guard let self else { return }
            self.session.setMicMuted(!self.session.micMuted)
        }, close: { [weak self] in self?.typer.close() }))
    }

    @objc private func toggleMenu() {
        guard !menu.isOpen, let button = statusItem?.button else { return menu.close() }
        typer.close()
        func closing(_ action: @escaping () -> Void) -> () -> Void {
            { [weak self] in self?.menu.close(); action() }
        }
        menu.open(StatusMenuView(session: session,
                                 changeKey: closing { [weak self] in self?.askForKey() },
                                 fixPermissions: closing { [weak self] in self?.askForPermissions() },
                                 connect: { [weak self] in
                                     if Preferences.apiKey == nil || !MacPermissions.allGranted { self?.menu.close() }
                                     self?.begin()
                                 },
                                 type: { [weak self] in self?.toggleTyper() }),
                  below: button)
    }

    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(GlideMark().path(in: CGRect(x: 2, y: 2, width: 11, height: 11)).cgPath)
            context.fillPath()
            context.setLineCap(.round)
            context.setLineWidth(1.5)
            for (from, to) in [(CGPoint(x: 11.2, y: 11.2), CGPoint(x: 15.6, y: 15.6)), (CGPoint(x: 14.2, y: 9.6), CGPoint(x: 16, y: 11.4)), (CGPoint(x: 9.6, y: 14.2), CGPoint(x: 11.4, y: 16))] {
                context.move(to: from)
                context.addLine(to: to)
            }
            context.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Glide"
        return image
    }

    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        let holder = NSMenuItem()
        holder.submenu = edit
        main.addItem(holder)
        return main
    }
}
