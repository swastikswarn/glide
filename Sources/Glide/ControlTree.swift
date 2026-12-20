import AppKit
import ApplicationServices

struct ScreenControl: Sendable, Equatable {
    let role: String
    let label: String
    let x: Int
    let y: Int

    var line: String { "\(role) \"\(label)\" @\(x),\(y)" }
}

enum ControlTree {
    private static let cap = 100
    private static let budget: TimeInterval = 1.5
    private static let useful: Set<String> = [
        "AXButton", "AXLink", "AXTextField", "AXTextArea", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton",
        "AXComboBox", "AXMenuItem", "AXMenuBarItem", "AXTab", "AXSlider", "AXDisclosureTriangle", "AXSearchField",
        "AXRow", "AXCell", "AXImage", "AXStaticText",
    ]
    private static let fields = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute,
        kAXValueAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute, kAXSelectedAttribute,
    ] as [String]

    private static let timeout: Void = { _ = AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5) }()

    private static func app(_ pid: pid_t) -> AXUIElement {
        timeout
        return AXUIElementCreateApplication(pid)
    }

    static func read(pid: pid_t, in bounds: CGRect) -> [ScreenControl] {
        let root = app(pid)
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let focused: AXUIElement? = value(kAXFocusedWindowAttribute, of: root)
        let deadline = Date().addingTimeInterval(budget)
        var queue = [(element: root, area: bounds)]
        var index = 0
        var found: [ScreenControl] = []

        while index < queue.count, found.count < cap, Date() < deadline {
            var (element, area) = queue[index]
            index += 1
            let node = Node(element)
            if node.role == "AXWindow", let focused, !CFEqual(element, focused) { continue }
            if ["AXMenu", "AXSheet", "AXPopover"].contains(node.role) { area = bounds }
            if let frame = node.frame, frame.width > 2, frame.height > 2 {
                let visible = frame.intersection(area)
                guard visible.width > 2, visible.height > 2 else { continue }
                if useful.contains(node.role), let label = node.label {
                    let center = ScreenMap.normalized(CGPoint(x: visible.midX, y: visible.midY), in: bounds)
                    if !found.contains(where: { $0.label == label && abs($0.x - center.x) < 12 && abs($0.y - center.y) < 12 }) {
                        found.append(ScreenControl(role: String(node.role.dropFirst(2)), label: label, x: center.x, y: center.y))
                    }
                }
                if node.role == "AXScrollArea" { area = visible }
            }
            if node.role == "AXMenuBarItem", !node.selected { continue }
            queue += children(of: element, node).map { ($0, area) }
        }
        return found
    }

    private static func children(of element: AXUIElement, _ node: Node) -> [AXUIElement] {
        guard node.children.count > 50 else { return node.children }
        let name = ["AXTable", "AXOutline"].contains(node.role) ? kAXVisibleRowsAttribute : kAXVisibleChildrenAttribute
        guard let visible: [AXUIElement] = value(name, of: element), !visible.isEmpty else { return node.children }
        let header: AXUIElement? = value(kAXHeaderAttribute, of: element)
        return [header].compactMap { $0 } + visible
    }

    private static func value<T>(_ name: String, of element: AXUIElement) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &raw) == .success else { return nil }
        return raw as? T
    }

    struct FocusState: @unchecked Sendable {
        var window: String?
        var field: String?
        var containsText: Bool?
        fileprivate(set) var element: AXUIElement?
    }

    static func focus(pid: pid_t, lookingFor text: String? = nil) -> FocusState {
        let root = app(pid)
        var state = FocusState()
        if let window: AXUIElement = value(kAXFocusedWindowAttribute, of: root) { state.window = Node(window).label }
        if let element: AXUIElement = value(kAXFocusedUIElementAttribute, of: root) {
            let node = Node(element)
            state.element = element
            state.field = [String(node.role.dropFirst(2)), node.label].compactMap { $0 }.joined(separator: ": ")
            if let text { state.containsText = node.contains(text) }
        }
        return state
    }

    static func field(_ element: AXUIElement, contains text: String) -> Bool? { Node(element).contains(text) }

    static func minimizeWindows(pid: pid_t) {
        for window: AXUIElement in value(kAXWindowsAttribute, of: app(pid)) ?? [] {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        }
    }

    private struct Node {
        var role = ""
        var label: String?
        var frame: CGRect?
        var children: [AXUIElement] = []
        var selected = false
        var secure = false
        var value: String?

        func contains(_ text: String) -> Bool? {
            guard !secure, let value else { return nil }
            func flat(_ string: String) -> String { string.components(separatedBy: .whitespacesAndNewlines).joined().lowercased() }
            return flat(value).contains(flat(text))
        }

        init(_ element: AXUIElement) {
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, fields as CFArray, AXCopyMultipleAttributeOptions(), &raw) == .success,
                  let values = raw as? [AnyObject], values.count == fields.count else { return }
            role = values[0] as? String ?? ""
            selected = values[9] as? Bool ?? false
            secure = (values[1] as? String) == "AXSecureTextField"
            value = values[5] as? String
            children = (values[8] as? [AnyObject] ?? []).filter { CFGetTypeID($0) == AXUIElementGetTypeID() }.map { $0 as! AXUIElement }

            var texts = [values[2], values[3], values[4]].compactMap { $0 as? String }
            if role == "AXStaticText", let text = value { texts.insert(text, at: 0) }
            if let text = texts.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).first(where: { !$0.isEmpty }) {
                label = String(text.prefix(60))
            } else if role.hasPrefix("AXText") || role == "AXComboBox" {
                label = secure ? "password field" : "unlabeled field"
            }

            var origin = CGPoint.zero, size = CGSize.zero
            if CFGetTypeID(values[6]) == AXValueGetTypeID(), CFGetTypeID(values[7]) == AXValueGetTypeID(),
               AXValueGetValue(values[6] as! AXValue, .cgPoint, &origin), AXValueGetValue(values[7] as! AXValue, .cgSize, &size) {
                frame = CGRect(origin: origin, size: size)
            }
        }
    }
}
