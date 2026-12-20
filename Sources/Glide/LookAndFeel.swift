import AppKit
import SwiftUI

enum Look {
    static let violet = Color(red: 0.49, green: 0.36, blue: 1.0)
    static let blue = Color(red: 0.24, green: 0.56, blue: 1.0)
    static let cyan = Color(red: 0.30, green: 0.84, blue: 1.0)
    static let wash = LinearGradient(colors: [cyan, blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// The menu-bar mark: a rounded pointer with a short wake behind it.
struct GlideMark: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * w, y: rect.minY + y * h)
        }
        let tip = at(0.00, 0.00)
        let right = at(1.00, 0.37)
        let notch = at(0.53, 0.53)
        let heel = at(0.37, 1.00)
        var path = Path()
        path.move(to: CGPoint(x: (heel.x + tip.x) / 2, y: (heel.y + tip.y) / 2))
        let corners = [tip, right, notch, heel]
        let radii: [CGFloat] = [0.10, 0.09, 0.07, 0.09].map { $0 * min(w, h) }
        for i in corners.indices {
            path.addArc(tangent1End: corners[i], tangent2End: corners[(i + 1) % corners.count], radius: radii[i])
        }
        path.closeSubpath()
        return path
    }
}

extension View {
    func glideBubble(_ radius: CGFloat) -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            shape.fill(Color(red: 0.07, green: 0.07, blue: 0.12).opacity(0.92))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        }
        .environment(\.colorScheme, .dark)
    }
}

struct GlideError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
