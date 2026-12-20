import AppKit
import SwiftUI

@MainActor
final class CursorLayer {
    enum Mood { case offline, listening, hearing, working }

    private let pointerState = PointerState()
    private lazy var pointer = Self.makePanel(PointerBadge(state: pointerState), size: CGSize(width: 72, height: 48))
    private let captionState = CaptionState()
    private var caption: NSPanel?
    private var highlightPanel: NSPanel?
    private var timer: Timer?
    private var position: CGPoint?
    private var lastStep = 0.0
    private(set) var pointerVisible = false
    private var hideCaptionTask: Task<Void, Never>?
    private var hideHighlightTask: Task<Void, Never>?

    var mood: Mood {
        get { pointerState.mood }
        set { if pointerState.mood != newValue { pointerState.mood = newValue } }
    }

    var level: CGFloat = 0 {
        didSet { if mood == .hearing { pointerState.level = level } }
    }

    func show() {
        followCursor()
        pointer.orderFrontRegardless()
        pointerVisible = true
    }

    func hidePointer() {
        pointerVisible = false
        pointer.orderOut(nil)
        if caption == nil { stopFollowing() }
    }

    func hide() {
        hideCaption()
        clearHighlight()
        hidePointer()
    }

    private func followCursor() {
        guard timer == nil else { return }
        step()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopFollowing() {
        timer?.invalidate()
        timer = nil
        position = nil
    }

    private func step() {
        let mouse = NSEvent.mouseLocation
        let target = CGPoint(x: mouse.x + 8, y: mouse.y - 58)
        let current = position ?? target
        guard hypot(target.x - current.x, target.y - current.y) > 0.3 || position == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let part = Self.catchUp(after: now - lastStep)
        lastStep = now
        let next = CGPoint(x: current.x + (target.x - current.x) * part, y: current.y + (target.y - current.y) * part)
        position = next
        pointer.setFrameOrigin(next)
        placeCaption()
    }

    static func catchUp(after seconds: Double) -> Double { 1 - exp(-min(max(seconds, 1 / 120), 0.2) / 0.025) }

    func showCaption(_ text: String, for seconds: Double? = nil) {
        hideCaptionTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        followCursor()
        captionState.text = Self.tail(trimmed)
        let size = CaptionBubble.size(for: captionState.text)
        let panel = caption ?? Self.makePanel(CaptionBubble(state: captionState), size: size)
        panel.setContentSize(size)
        if caption == nil {
            caption = panel
            panel.alphaValue = 0
        }
        placeCaption()
        panel.orderFrontRegardless()
        Self.fade(panel, to: 1)
        if let seconds { hideCaption(after: seconds) }
    }

    func hideCaption(after seconds: Double = 0) {
        hideCaptionTask?.cancel()
        guard seconds > 0 else {
            if let caption { Self.fade(caption, to: 0) { caption.orderOut(nil) } }
            caption = nil
            if !pointerVisible { stopFollowing() }
            return
        }
        hideCaptionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            guard !Task.isCancelled else { return }
            self?.hideCaption()
        }
    }

    private func placeCaption() {
        guard let caption, let position else { return }
        let size = caption.frame.size
        let mouse = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        var origin = CGPoint(x: position.x, y: position.y - size.height + 22)
        if origin.y < area.minY { origin.y = mouse.y + 6 }
        origin.x = max(area.minX, min(origin.x, area.maxX - size.width))
        caption.setFrameOrigin(origin)
    }

    static func tail(_ text: String, limit: Int = 280) -> String {
        guard text.count > limit else { return text }
        let end = text.suffix(limit)
        return "…" + (end.firstIndex(of: " ").map { String(end[end.index(after: $0)...]) } ?? String(end))
    }

    func highlight(_ rect: CGRect, label: String?) {
        clearHighlight()
        let frame = ScreenMap.appKitRect(rect.insetBy(dx: -HighlightBox.margin, dy: -HighlightBox.margin))
        let panel = Self.makePanel(HighlightBox(label: label), size: frame.size)
        panel.setFrameOrigin(frame.origin)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        Self.fade(panel, to: 1)
        highlightPanel = panel
        hideHighlightTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled else { return }
            self?.clearHighlight()
        }
    }

    func clearHighlight() {
        hideHighlightTask?.cancel()
        if let panel = highlightPanel { Self.fade(panel, to: 0) { panel.orderOut(nil) } }
        highlightPanel = nil
    }

    private static func fade(_ panel: NSPanel, to alpha: CGFloat, then done: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = alpha
        }, completionHandler: { MainActor.assumeIsolated { done?() } })
    }

    private static func makePanel<V: View>(_ view: V, size: CGSize) -> NSPanel {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}

private final class PointerState: ObservableObject {
    @Published var mood: CursorLayer.Mood = .offline
    @Published var level: CGFloat = 0
}

private struct PointerBadge: View {
    @ObservedObject var state: PointerState

    private var colors: [Color] {
        switch state.mood {
        case .offline: [Color(white: 0.62), Color(white: 0.42)]
        case .listening: [Look.cyan, Look.blue]
        case .hearing: [Color(red: 0.35, green: 0.95, blue: 0.75), Look.cyan]
        case .working: [Look.violet, Color(red: 0.95, green: 0.40, blue: 0.85)]
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GlideMark()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(GlideMark().stroke(.white, style: StrokeStyle(lineWidth: 1.75, lineJoin: .round)))
                .frame(width: 19, height: 19)
                .shadow(color: .black.opacity(0.28), radius: 2.5, y: 1.5)
                .shadow(color: colors[1].opacity(state.mood == .offline ? 0 : 0.55), radius: 7)
                .offset(x: 14, y: 10)
            Group {
                if state.mood == .hearing { MeterBars(level: state.level) }
                if state.mood == .working { WorkSpinner(color: colors[0]) }
            }
            .offset(x: 35, y: 23)
        }
        .frame(width: 72, height: 48, alignment: .topLeading)
        .animation(.spring(duration: 0.28), value: state.mood)
    }
}

private struct MeterBars: View {
    let level: CGFloat
    private let weights: [CGFloat] = [0.55, 1, 0.75, 0.45]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule().fill(.white).frame(width: 2.5, height: 3 + 10 * level * weights[i])
            }
        }
        .frame(width: 24, height: 17)
        .background(Capsule().fill(.black.opacity(0.62)))
        .animation(.easeOut(duration: 0.1), value: level)
    }
}

private struct WorkSpinner: View {
    let color: Color
    @State private var spinning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 9, height: 9)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: 0.8).repeatForever(autoreverses: false), value: spinning)
            .padding(4)
            .background(Circle().fill(color))
            .onAppear { spinning = true }
    }
}

private final class CaptionState: ObservableObject {
    @Published var text = ""
}

private struct CaptionBubble: View {
    @ObservedObject var state: CaptionState
    private static let margin: CGFloat = 14
    private static let padding = CGSize(width: 13, height: 9)
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)

    static func size(for text: String) -> CGSize {
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: 290, height: CGFloat.infinity),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        return CGSize(width: ceil(bounds.width) + 2 + 2 * (padding.width + margin), height: ceil(bounds.height) + 2 + 2 * (padding.height + margin))
    }

    var body: some View {
        Text(state.text)
            .font(Font(Self.font))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, Self.padding.width)
            .padding(.vertical, Self.padding.height)
            .glideBubble(15)
            .padding(Self.margin)
    }
}

private struct HighlightBox: View {
    static let margin: CGFloat = 40
    let label: String?
    @State private var settled = false

    var body: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(Look.wash, lineWidth: 3)
            .shadow(color: Look.blue.opacity(0.8), radius: 9)
            .padding(Self.margin - 7)
            .scaleEffect(settled ? 1 : 1.12)
            .overlay(alignment: .top) {
                if let label, !label.isEmpty {
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Look.wash).shadow(color: .black.opacity(0.3), radius: 4, y: 2))
                        .offset(y: 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.35)) { settled = true } }
    }
}
