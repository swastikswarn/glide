import AppKit

@MainActor
final class MacDriver {
    nonisolated static let stamp: Int64 = 0x474C4445

    private let source = CGEventSource(stateID: .privateState)
    private var holdingMouse = false
    private var held: [String] = []

    private var heldFlags: CGEventFlags {
        held.reduce(into: CGEventFlags()) { flags, name in
            if let modifier = KeyTable.modifiers[name] { flags.insert(modifier.flag) }
        }
    }

    func move(to target: CGPoint) async throws {
        let start = ScreenMap.cursor
        let distance = hypot(target.x - start.x, target.y - start.y)
        let duration = min(0.2, distance / 5000) + (holdingMouse ? 0.2 : 0)
        let began = ProcessInfo.processInfo.systemUptime
        var progress = 0.0
        while progress < 1 {
            try Task.checkCancellation()
            progress = duration > 0 ? min(1, (ProcessInfo.processInfo.systemUptime - began) / duration) : 1
            let eased = progress * progress * (3 - 2 * progress)
            let point = CGPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased)
            postMouse(holdingMouse ? .leftMouseDragged : .mouseMoved, at: progress < 1 ? point : target, button: .left)
            if progress < 1 { try await pause(0.008) }
        }
    }

    func click(at point: CGPoint, button: CGMouseButton = .left, count: Int = 1) async throws {
        for n in 1...count {
            try Task.checkCancellation()
            postMouse(down(button), at: point, button: button, clicks: n)
            await hold(0.025)
            postMouse(up(button), at: point, button: button, clicks: n)
            if n < count { try await pause(0.06) }
        }
    }

    func mouseDown(at point: CGPoint) {
        postMouse(.leftMouseDown, at: point, button: .left)
        holdingMouse = true
    }

    func mouseUp(at point: CGPoint) {
        holdingMouse = false
        postMouse(.leftMouseUp, at: point, button: .left)
    }

    func scroll(dx: Int, dy: Int) async throws {
        let steps = max(1, min(30, max(abs(dx), abs(dy)) / 60))
        var sent = (x: 0, y: 0)
        for step in 1...steps {
            try Task.checkCancellation()
            let x = dx * step / steps, y = dy * step / steps
            let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: Int32(-(y - sent.y)), wheel2: Int32(-(x - sent.x)), wheel3: 0)
            post(event, flags: heldFlags)
            sent = (x, y)
            try await pause(0.012)
        }
    }

    private func down(_ button: CGMouseButton) -> CGEventType {
        button == .left ? .leftMouseDown : button == .right ? .rightMouseDown : .otherMouseDown
    }

    private func up(_ button: CGMouseButton) -> CGEventType {
        button == .left ? .leftMouseUp : button == .right ? .rightMouseUp : .otherMouseUp
    }

    private func postMouse(_ type: CGEventType, at point: CGPoint, button: CGMouseButton, clicks: Int = 1) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: Int64(clicks)) }
        post(event, flags: heldFlags)
    }

    func press(_ text: String, times: Int = 1) async throws {
        let chord = try KeyTable.parse(text)
        for _ in 0..<max(1, min(times, 50)) {
            try Task.checkCancellation()
            await tap(chord)
            try await pause(0.02)
        }
    }

    private func tap(_ chord: KeyTable.Chord) async {
        var flags = heldFlags
        for name in chord.modifiers {
            flags.insert(KeyTable.modifiers[name]!.flag)
            postKey(KeyTable.modifiers[name]!.code, down: true, flags: flags)
        }
        if let key = chord.key {
            postKey(KeyTable.codes[key]!, down: true, flags: flags)
            await hold(0.015)
            postKey(KeyTable.codes[key]!, down: false, flags: flags)
        }
        for name in chord.modifiers.reversed() {
            flags.remove(KeyTable.modifiers[name]!.flag)
            postKey(KeyTable.modifiers[name]!.code, down: false, flags: flags.union(heldFlags))
        }
    }

    func keyDown(_ text: String) throws {
        let chord = try KeyTable.parse(text)
        for name in chord.modifiers + [chord.key].compactMap({ $0 }) where !held.contains(name) {
            held.append(name)
            postKey(code(name), down: true, flags: heldFlags)
        }
    }

    func keyUp(_ text: String) throws {
        let chord = try KeyTable.parse(text)
        for name in chord.modifiers + [chord.key].compactMap({ $0 }) {
            held.removeAll { $0 == name }
            postKey(code(name), down: false, flags: heldFlags)
        }
    }

    private func code(_ name: String) -> CGKeyCode { KeyTable.modifiers[name]?.code ?? KeyTable.codes[name]! }

    func type(_ text: String) async throws {
        if text.contains(where: \.isNewline) { return try await paste(text) }
        for character in text {
            try Task.checkCancellation()
            let stroke = KeyTable.stroke(for: character)
            let units = Array(String(character).utf16)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: stroke?.code ?? 0, keyDown: down)
                event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                post(event, flags: stroke?.shift == true ? .maskShift : [])
            }
            try await pause(0.005)
        }
    }

    private func paste(_ text: String) async throws {
        let board = NSPasteboard.general
        let saved = (board.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        board.writeObjects([item])
        let ours = board.changeCount
        await tap(KeyTable.Chord(modifiers: ["cmd"], key: "v"))
        try? await pause(0.6)
        guard board.changeCount == ours else { return }
        board.clearContents()
        board.writeObjects(saved.map { entries in
            let restored = NSPasteboardItem()
            for (type, data) in entries { restored.setData(data, forType: type) }
            return restored
        })
        try Task.checkCancellation()
    }

    private func postKey(_ code: CGKeyCode, down: Bool, flags: CGEventFlags) {
        post(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down), flags: flags.union(KeyTable.hardwareFlags(for: code)))
    }

    static let mediaKeys: [String: Int] = [
        "volume_up": 0, "volume_down": 1, "mute": 7, "brightness_up": 2, "brightness_down": 3,
        "play_pause": 16, "next_track": 17, "previous_track": 18,
    ]

    func pressMedia(_ name: String, times: Int) async throws {
        guard let key = Self.mediaKeys[name] else { throw GlideError("Unknown key \"\(name)\"") }
        for _ in 0..<max(1, min(times, 16)) {
            try Task.checkCancellation()
            for state in [0xA, 0xB] {
                let event = NSEvent.otherEvent(
                    with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                    timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: key << 16 | state << 8, data2: -1
                )
                post(event?.cgEvent, flags: CGEventFlags(rawValue: UInt64(state << 8)))
            }
            try await pause(0.06)
        }
    }

    private func post(_ event: CGEvent?, flags: CGEventFlags) {
        event?.flags = flags
        event?.setIntegerValueField(.eventSourceUserData, value: Self.stamp)
        event?.post(tap: .cghidEventTap)
    }

    func releaseAll() {
        if holdingMouse { mouseUp(at: ScreenMap.cursor) }
        while let name = held.popLast() { postKey(code(name), down: false, flags: heldFlags) }
    }

    func showDesktop() async throws -> [String] {
        let display = CGDisplayBounds(ScreenMap.displayUnderCursor())
        for _ in 0..<2 {
            try await walkToDesktop(on: display)
            let covering = DesktopProbe.coveringApps(on: display)
            if covering.isEmpty { break }
            for app in covering {
                if app == DesktopProbe.finder { ControlTree.minimizeWindows(pid: app.processIdentifier) } else { app.hide() }
            }
            for _ in 0..<6 where !DesktopProbe.coveringApps(on: display).isEmpty { try await pause(0.1) }
        }
        guard DesktopProbe.desktopVisible(on: display) else { throw GlideError("Another Space came back to the front. Try once more.") }
        return DesktopProbe.coveringApps(on: display).compactMap(\.localizedName)
    }

    private func walkToDesktop(on display: CGRect) async throws {
        var direction = "left"
        for _ in 0..<24 {
            if DesktopProbe.desktopVisible(on: display) { return }
            let before = DesktopProbe.windowIDs()
            try await press("ctrl+" + direction)
            var moved = false
            for _ in 0..<12 where !moved {
                try await pause(0.1)
                moved = DesktopProbe.windowIDs() != before
            }
            if moved {
                try await pause(0.5)
            } else if direction == "left" {
                direction = "right"
            } else {
                break
            }
        }
        guard !DesktopProbe.desktopVisible(on: display) else { return }
        throw GlideError("Couldn't get to the desktop. Leave full screen with ctrl+cmd+f and try again.")
    }

    func openURL(_ text: String) throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasScheme = trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) != nil
        let full = hasScheme ? trimmed : "https://" + trimmed
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host?.isEmpty == false else {
            throw GlideError("Only http and https links can be opened")
        }
        guard NSWorkspace.shared.open(url) else { throw GlideError("Couldn't open \(full)") }
        return "Opened \(full) in the default browser"
    }

    func openApp(_ name: String) async throws -> String {
        guard let url = Self.findApp(name) else { throw GlideError("No app called \"\(name)\" is installed") }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
        return "Opened \(url.deletingPathExtension().lastPathComponent)"
    }

    static func findApp(_ name: String) -> URL? {
        func plain(_ name: String) -> String { name.lowercased().filter { $0.isLetter || $0.isNumber } }
        let wanted = plain(name.replacingOccurrences(of: ".app", with: ""))
        guard !wanted.isEmpty else { return nil }
        let folders = [
            "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
            "/System/Library/CoreServices", "/System/Volumes/Preboot/Cryptexes/App/System/Applications",
            NSHomeDirectory() + "/Applications",
        ]
        let apps = folders.flatMap { folder in
            (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)) ?? []
        }.filter { $0.pathExtension == "app" }
        func title(_ url: URL) -> String { plain(url.deletingPathExtension().lastPathComponent) }
        return apps.first { title($0) == wanted } ?? apps.filter { title($0).contains(wanted) }.min { title($0).count < title($1).count }
    }

    func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func hold(_ seconds: Double) async { try? await pause(seconds) }
}
