import AppKit

enum DesktopProbe {
    static var finder: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    }

    private struct ListedWindow {
        let number: Int
        let layer: Int
        let pid: pid_t
        let bounds: CGRect
        let alpha: Double
    }

    private static func windows() -> [ListedWindow] {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return raw.compactMap { info in
            guard let number = info[kCGWindowNumber as String] as? Int,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let box = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: box) else { return nil }
            return ListedWindow(number: number, layer: layer, pid: pid, bounds: bounds, alpha: info[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }

    static func desktopVisible(on display: CGRect) -> Bool {
        guard let finder = finder?.processIdentifier else { return false }
        let iconLayer = Int(CGWindowLevelForKey(.desktopIconWindow))
        return windows().contains { $0.pid == finder && $0.layer == iconLayer && $0.bounds.intersects(display) }
    }

    static func coveringApps(on display: CGRect) -> [NSRunningApplication] {
        let hits = windows().filter {
            let visible = $0.bounds.intersection(display)
            return $0.layer == 0 && $0.alpha > 0 && $0.pid != getpid() && visible.width > 60 && visible.height > 60
        }
        return Set(hits.map(\.pid)).compactMap(NSRunningApplication.init(processIdentifier:))
    }

    static func desktopClear(on display: CGRect) -> Bool {
        coveringApps(on: display).isEmpty && desktopVisible(on: display)
    }

    static func windowIDs() -> Set<Int> {
        Set(windows().filter { $0.layer <= 0 }.map(\.number))
    }
}
