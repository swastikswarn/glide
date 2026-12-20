import AppKit
import ScreenCaptureKit
import Vision

struct ScreenShot {
    let bounds: CGRect
    let image: CGImage

    func jpeg() throws -> Data {
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.75]) else {
            throw GlideError("Couldn't encode the screenshot")
        }
        return data
    }

    var stamp: [UInt8] { Self.stamp(of: image) }

    static func stamp(of image: CGImage) -> [UInt8] {
        let width = 48, height = 30
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
            context?.interpolationQuality = .medium
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    static func differs(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count else { return true }
        return zip(a, b).filter { abs(Int($0) - Int($1)) > 10 }.count >= 4
    }

    func words() -> [ScreenControl] {
        let request = VNRecognizeTextRequest()
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).prefix(80).compactMap { result in
            guard let text = result.topCandidates(1).first?.string else { return nil }
            let box = result.boundingBox
            return ScreenControl(
                role: "Text",
                label: String(text.prefix(60)),
                x: Int(box.midX * ScreenMap.scale),
                y: Int((1 - box.midY) * ScreenMap.scale)
            )
        }
    }
}

struct ScreenSettle {
    let hold: Double
    let limit: Double
    private let start: [UInt8]
    private var last: [UInt8]
    private var changedAt = 0.0
    private var moved = false

    init(hold: Double, limit: Double, start: [UInt8]) {
        self.hold = hold
        self.limit = limit
        self.start = start
        last = start
    }

    mutating func finished(_ sample: [UInt8], at time: Double) -> Bool {
        if ScreenShot.differs(sample, last) {
            last = sample
            changedAt = time
        }
        if ScreenShot.differs(sample, start) { moved = true }
        return time >= limit || (moved && time - changedAt >= hold)
    }
}

enum ScreenMap {
    static let scale: CGFloat = 999

    static var cursor: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func displays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }

    static func displayUnderCursor() -> CGDirectDisplayID {
        displays().first { CGDisplayBounds($0).contains(cursor) } ?? CGMainDisplayID()
    }

    static func capture(_ display: CGDirectDisplayID = displayUnderCursor()) async throws -> ScreenShot {
        ScreenShot(bounds: CGDisplayBounds(display), image: try await picture(of: display, maxSide: 1536, cursor: true))
    }

    static func peek() async -> [UInt8]? {
        (try? await picture(of: displayUnderCursor(), maxSide: 192, cursor: false)).map(ScreenShot.stamp(of:))
    }

    static func fullStill(of display: CGDirectDisplayID, area: CGRect) async throws -> CGImage {
        try await picture(of: display, area: area, maxSide: .infinity, cursor: false)
    }

    @MainActor private static var filters: [CGDirectDisplayID: (filter: SCContentFilter, bounds: CGRect)] = [:]

    @MainActor private static func picture(of display: CGDirectDisplayID, area: CGRect? = nil, maxSide: CGFloat, cursor: Bool) async throws -> CGImage {
        let bounds = CGDisplayBounds(display)
        let area = area ?? bounds
        func shoot(_ filter: SCContentFilter) async throws -> CGImage {
            let scale = min(CGFloat(filter.pointPixelScale), maxSide / max(area.width, area.height))
            let config = SCStreamConfiguration()
            config.sourceRect = area.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            config.width = Int(area.width * scale)
            config.height = Int(area.height * scale)
            config.showsCursor = cursor
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        if let kept = filters[display], kept.bounds == bounds, let image = try? await shoot(kept.filter) { return image }

        filters[display] = nil
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let shareable = content.displays.first(where: { $0.displayID == display }) else {
            throw GlideError("No display to capture")
        }
        let own = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: shareable, excludingApplications: own, exceptingWindows: [])
        if !own.isEmpty { filters[display] = (filter, bounds) }
        return try await shoot(filter)
    }

    static func point(x: Double, y: Double, in bounds: CGRect) -> CGPoint {
        let nx = min(max(CGFloat(x), 0), scale) / scale
        let ny = min(max(CGFloat(y), 0), scale) / scale
        return CGPoint(
            x: bounds.minX + (nx * (bounds.width - 1)).rounded(),
            y: bounds.minY + (ny * (bounds.height - 1)).rounded()
        )
    }

    static func avoidCorner(_ point: CGPoint, in bounds: CGRect) -> CGPoint {
        let inset = bounds.insetBy(dx: 5, dy: 5)
        let x = min(max(point.x, inset.minX), inset.maxX - 1)
        let y = min(max(point.y, inset.minY), inset.maxY - 1)
        return x != point.x && y != point.y ? CGPoint(x: x, y: y) : point
    }

    static func normalized(_ point: CGPoint, in bounds: CGRect) -> (x: Int, y: Int) {
        (
            Int(((point.x - bounds.minX) / (bounds.width - 1) * scale).rounded()),
            Int(((point.y - bounds.minY) / (bounds.height - 1) * scale).rounded())
        )
    }

    static func appKitRect(_ rect: CGRect) -> CGRect {
        let height = CGDisplayBounds(CGMainDisplayID()).height
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}
