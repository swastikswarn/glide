import AppKit
import ApplicationServices

@MainActor
final class ActionRunner {
    let driver = MacDriver()
    private let overlay: CursorLayer
    var bounds = CGDisplayBounds(CGMainDisplayID())
    private var before: [UInt8]?
    private var typed: (text: String, field: AXUIElement)?

    init(overlay: CursorLayer) { self.overlay = overlay }

    private static func number(_ text: String) -> [String: Any] { ["type": "NUMBER", "description": text] }
    private static func string(_ text: String) -> [String: Any] { ["type": "STRING", "description": text] }
    private static func flag(_ text: String) -> [String: Any] { ["type": "BOOLEAN", "description": text] }
    private static let axis: [String: Any] = ["type": "NUMBER"]

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any] = [:], required: [String] = []) -> [String: Any] {
        var declaration: [String: Any] = ["name": name, "description": description, "behavior": "BLOCKING"]
        if !properties.isEmpty {
            var schema: [String: Any] = ["type": "OBJECT", "properties": properties]
            if !required.isEmpty { schema["required"] = required }
            declaration["parameters"] = schema
        }
        return declaration
    }

    static let hangUp = "end_call"
    static let lookOnly: Set<String> = ["highlight", "look_again", "save_screenshot", "wait", hangUp]
    static let leavesScreen: Set<String> = ["highlight", "save_screenshot", "key_down", "key_up", hangUp]

    static let functions: [[String: Any]] = [
        tool("click", "Click the left mouse button at x, y.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("double_click", "Double-click at x, y. Opens Finder items and selects a word.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("triple_click", "Triple-click at x, y to select a line or paragraph.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("right_click", "Open the context menu at x, y.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("middle_click", "Middle-click at x, y, usually to open a link in a new tab.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("move", "Move the pointer to x, y so hover controls appear.", ["x": axis, "y": axis], required: ["x", "y"]),
        tool("mouse_down", "Hold the left mouse button, optionally at x, y.", ["x": axis, "y": axis]),
        tool("mouse_up", "Release the left mouse button, optionally at x, y.", ["x": axis, "y": axis]),
        tool("drag_and_drop", "Drag from x, y to destination_x, destination_y.", ["x": axis, "y": axis, "destination_x": axis, "destination_y": axis], required: ["x", "y", "destination_x", "destination_y"]),
        tool("scroll", "Scroll under x, y.", [
            "x": axis, "y": axis,
            "direction": ["type": "STRING", "enum": ["up", "down", "left", "right"]] as [String: Any],
            "amount": number("Scroll distance in points. Defaults to 500."),
        ], required: ["direction"]),
        tool("type", "Type into the focused field. If x and y are given, click there first.", [
            "text": string("The exact text to type"), "x": axis, "y": axis,
            "clear_first": flag("Select and replace the current field contents"),
            "press_enter": flag("Press Return after typing, to submit or send"),
        ], required: ["text"]),
        tool("press_key", "Press a single key such as enter, tab, escape, backspace, an arrow, or f5.", ["key": string("Key name"), "times": number("Repeat count, default 1")], required: ["key"]),
        tool("hotkey", "Press a shortcut such as cmd+c. ctrl+left and ctrl+right change Spaces.", ["keys": string("Shortcut text")], required: ["keys"]),
        tool("system_key", "Press a media or brightness key.", [
            "key": ["type": "STRING", "enum": MacDriver.mediaKeys.keys.sorted()] as [String: Any], "times": number("Repeat count, default 1"),
        ], required: ["key"]),
        tool("key_down", "Hold a key until key_up, for actions such as shift-click.", ["key": string("Key name")], required: ["key"]),
        tool("key_up", "Release a key that key_down is holding.", ["key": string("Key name")], required: ["key"]),
        tool("wait", "Pause while the screen finishes loading.", ["seconds": number("Between 0.5 and 10")], required: ["seconds"]),
        tool("look_again", "Take a fresh look at the screen without acting. Optionally switch display.", ["display": number("Display number, starting at 1")]),
        tool("save_screenshot", "Save a screenshot file for the user. Optional edges crop the image.", [
            "left": axis, "top": axis, "right": axis, "bottom": axis,
        ]),
        tool("open_app", "Launch a Mac app or bring it forward.", ["name": string("App name")], required: ["name"]),
        tool("show_desktop", "Reveal the desktop, including from a full screen app. Does not close windows."),
        tool("navigate", "Open an http or https address in the default browser.", ["url": string("Web address")], required: ["url"]),
        tool("go_back", "Go back in the browser or Finder."),
        tool("go_forward", "Go forward in the browser or Finder."),
        tool("highlight", "Draw a labeled box on screen without clicking, when the user asks where something is.", [
            "x": number("Center x"), "y": number("Center y"), "width": axis, "height": axis, "label": string("Short label"),
        ], required: ["x", "y"]),
        tool(hangUp, "End the call when the user says goodbye or asks to stop listening."),
    ]

    static let declarations: [[String: Any]] = [["functionDeclarations": functions]]

    func run(_ call: ModelCall) async throws -> [String: Any] {
        guard AXIsProcessTrusted() else {
            throw GlideError("Glide lacks the Accessibility permission. Ask the user to turn it on in System Settings > Privacy & Security > Accessibility.")
        }
        overlay.clearHighlight()
        before = nil
        let result = try await perform(call)
        try await settle(after: call)
        return ["result": result]
    }

    private func perform(_ call: ModelCall) async throws -> String {
        let args = call.args
        switch call.name {
        case "click": try await click(args)
        case "double_click": try await click(args, count: 2)
        case "triple_click": try await click(args, count: 3)
        case "right_click": try await click(args, button: .right)
        case "middle_click": try await click(args, button: .center)
        case "move":
            let target = try point(args)
            await glance()
            try await driver.move(to: target)
        case "mouse_down": driver.mouseDown(at: try await reach(args))
        case "mouse_up": driver.mouseUp(at: try await reach(args))
        case "drag_and_drop": try await drag(args)
        case "scroll": try await scroll(args)
        case "type": try await type(args)
        case "press_key": try await press(try text(args, "key"), times: number(args, "times"))
        case "hotkey": try await press(try text(args, "keys"))
        case "system_key":
            await glance()
            try await driver.pressMedia(try text(args, "key"), times: Int(clamped: number(args, "times") ?? 1))
        case "key_down": try driver.keyDown(try text(args, "key"))
        case "key_up": try driver.keyUp(try text(args, "key"))
        case "wait": try await driver.pause(min(max(number(args, "seconds") ?? 1, 0.5), 10))
        case "look_again": return try switchDisplay(number(args, "display"))
        case "save_screenshot": return try await saveScreenshot(args)
        case "open_app":
            await glance()
            return try await driver.openApp(try text(args, "name"))
        case "show_desktop":
            await glance()
            let left = try await driver.showDesktop()
            return left.isEmpty ? "The desktop is showing" : "On the desktop, but still in front of it: \(left.joined(separator: ", "))"
        case "navigate":
            await glance()
            return try driver.openURL(try text(args, "url"))
        case "go_back": try await press("cmd+[")
        case "go_forward": try await press("cmd+]")
        case "highlight": try highlight(args)
        default: throw GlideError("There is no tool called \(call.name)")
        }
        return "done"
    }

    private func glance() async { before = await ScreenMap.peek() }

    private func settle(after call: ModelCall) async throws {
        let (hold, limit) = Self.waitPlan(after: call)
        guard limit > 0 else { return }
        guard let before else { return try await driver.pause(limit) }
        var settle = ScreenSettle(hold: hold, limit: limit, start: before)
        let start = Date()
        while true {
            try await driver.pause(0.03)
            let picture = await ScreenMap.peek()
            let time = Date().timeIntervalSince(start)
            if picture.map({ settle.finished($0, at: time) }) ?? (time >= limit) { return }
        }
    }

    static func waitPlan(after call: ModelCall) -> (hold: Double, limit: Double) {
        let key = (call.args["key"] ?? call.args["keys"]) as? String
        let pressesReturn = call.args["press_enter"] as? Bool == true || key.flatMap { try? KeyTable.parse($0).key } == "enter"
        switch call.name {
        case "wait", "look_again", "save_screenshot", "highlight", "key_down", "key_up": return (0, 0)
        case "press_key" where pressesReturn, "hotkey" where pressesReturn, "type" where pressesReturn: return (0.4, 1.5)
        case "open_app", "navigate": return (0.5, 1.8)
        case "go_back", "go_forward": return (0.35, 1.2)
        case "click", "double_click", "press_key", "hotkey", "type": return (0.2, 0.7)
        default: return (0.15, 0.35)
        }
    }

    func observe(after call: ModelCall) async throws -> (shot: ScreenShot, facts: [String: Any]) {
        let display = ScreenMap.displayUnderCursor()
        bounds = CGDisplayBounds(display)
        async let picture = ScreenMap.capture(display)
        let desktop = DesktopProbe.desktopClear(on: bounds)
        guard let app = desktop ? DesktopProbe.finder : NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else {
            return (try await picture, [:])
        }
        let pid = app.processIdentifier, area = bounds
        let typing = call.name == "type" ? call.args["text"] as? String : nil
        let earlier = call.name == "type" ? nil : typed
        var (focus, elements, stillThere) = await Task.detached {
            (ControlTree.focus(pid: pid, lookingFor: typing), ControlTree.read(pid: pid, in: area), earlier.flatMap { ControlTree.field($0.field, contains: $0.text) })
        }.value
        let shot = try await picture
        if elements.filter({ $0.role != "MenuBarItem" }).count < 8 { elements += await Task.detached { shot.words() }.value }

        if let typing {
            typed = focus.containsText == true ? focus.element.map { (typing, $0) } : nil
        } else if stillThere != true {
            typed = nil
        }
        if call.args["press_enter"] as? Bool == true { (stillThere, focus.containsText) = (typed == nil ? nil : true, nil) }

        var facts: [String: Any] = [
            "app": app.localizedName ?? "unknown",
            "focused": focus.field ?? "nothing",
            "elements": elements.map(\.line),
        ]
        facts["window"] = desktop ? "none, the desktop is showing" : focus.window
        facts["typed_text_is_in_focused_field"] = focus.containsText
        facts["typed_text_still_in_field"] = stillThere
        return (shot, facts)
    }

    private func reach(_ args: [String: Any]) async throws -> CGPoint {
        let target = optionalPoint(args)
        if let target { try await driver.move(to: target) }
        await glance()
        return target ?? ScreenMap.cursor
    }

    private func click(_ args: [String: Any], button: CGMouseButton = .left, count: Int = 1) async throws {
        _ = try point(args)
        try await driver.click(at: try await reach(args), button: button, count: count)
    }

    private func press(_ keys: String, times: Double? = nil) async throws {
        await glance()
        try await driver.press(keys, times: Int(clamped: times ?? 1))
    }

    private func drag(_ args: [String: Any]) async throws {
        let start = try point(args), end = try point(args, "destination_x", "destination_y")
        try await driver.move(to: start)
        driver.mouseDown(at: start)
        try await driver.pause(0.15)
        try await driver.move(to: end)
        await glance()
        driver.mouseUp(at: end)
    }

    private func scroll(_ args: [String: Any]) async throws {
        let amount = Int(clamped: min(max(number(args, "amount") ?? 500, 20), 5000))
        let delta: (Int, Int)
        switch try text(args, "direction") {
        case "up": delta = (0, -amount)
        case "down": delta = (0, amount)
        case "left": delta = (-amount, 0)
        case "right": delta = (amount, 0)
        case let other: throw GlideError("Unknown direction \(other)")
        }
        _ = try await reach(args)
        try await driver.scroll(dx: delta.0, dy: delta.1)
    }

    private func type(_ args: [String: Any]) async throws {
        let value = try text(args, "text")
        if optionalPoint(args) != nil {
            try await click(args)
            try await driver.pause(0.15)
        }
        if args["clear_first"] as? Bool == true {
            try await driver.press("cmd+a")
            try await driver.press("backspace")
        }
        guard args["press_enter"] as? Bool == true else {
            await glance()
            return try await driver.type(value)
        }
        try await driver.type(value)
        try await driver.pause(0.1)
        try await press("enter")
    }

    private func switchDisplay(_ number: Double?) throws -> String {
        let displays = ScreenMap.displays()
        if let number {
            let index = Int(clamped: number)
            guard displays.indices.contains(index - 1) else { throw GlideError("There are \(displays.count) displays, numbered from 1") }
            let area = CGDisplayBounds(displays[index - 1])
            CGWarpMouseCursorPosition(CGPoint(x: area.midX, y: area.midY))
        }
        let current = (displays.firstIndex(of: ScreenMap.displayUnderCursor()) ?? 0) + 1
        return "Showing display \(current) of \(displays.count)"
    }

    private func saveScreenshot(_ args: [String: Any]) async throws -> String {
        var area = bounds
        if !Set(args.keys).isDisjoint(with: ["left", "top", "right", "bottom"]) {
            let from = try place(args, "left", "top"), to = try place(args, "right", "bottom")
            guard to.x - from.x >= 8, to.y - from.y >= 8 else { throw GlideError("That area is empty. Give left, top, right and bottom.") }
            area = CGRect(x: from.x, y: from.y, width: to.x - from.x, height: to.y - from.y)
        }
        let display = ScreenMap.displays().first { CGDisplayBounds($0) == bounds } ?? ScreenMap.displayUnderCursor()
        let image = try await ScreenMap.fullStill(of: display, area: area)
        let chosen = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") ?? ""
        let path = (chosen as NSString).expandingTildeInPath
        let folder = URL(fileURLWithPath: path.hasPrefix("/") && FileManager.default.fileExists(atPath: path) ? path : NSHomeDirectory() + "/Desktop")
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let file = folder.appendingPathComponent("Screenshot \(time.string(from: Date())).png")
        try await Task.detached {
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file, options: .withoutOverwriting)
        }.value
        return "Saved as \(file.lastPathComponent) in the folder \(folder.lastPathComponent)"
    }

    private func highlight(_ args: [String: Any]) throws {
        let center = try place(args, "x", "y")
        let width = max(44, CGFloat(number(args, "width") ?? 0) / ScreenMap.scale * bounds.width)
        let height = max(32, CGFloat(number(args, "height") ?? 0) / ScreenMap.scale * bounds.height)
        overlay.highlight(CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height), label: args["label"] as? String)
    }

    private func number(_ args: [String: Any], _ name: String) -> Double? {
        let value = args[name] as? Double ?? (args[name] as? String).flatMap(Double.init)
        return value?.isFinite == true ? value : nil
    }

    private func text(_ args: [String: Any], _ name: String) throws -> String {
        guard let value = args[name] as? String, !value.isEmpty else { throw GlideError("Missing \(name)") }
        return value
    }

    private func optionalPoint(_ args: [String: Any]) -> CGPoint? { try? point(args) }

    private func point(_ args: [String: Any], _ xName: String = "x", _ yName: String = "y") throws -> CGPoint {
        ScreenMap.avoidCorner(try place(args, xName, yName), in: bounds)
    }

    private func place(_ args: [String: Any], _ xName: String, _ yName: String) throws -> CGPoint {
        guard let x = number(args, xName), let y = number(args, yName) else { throw GlideError("Missing \(xName) or \(yName)") }
        return ScreenMap.point(x: x, y: y, in: bounds)
    }
}

extension Int {
    init(clamped value: Double) { self = Int(Swift.min(Swift.max(value, -1_000_000), 1_000_000)) }
}
