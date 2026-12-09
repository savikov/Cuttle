import SwiftUI

struct CuttleSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: 12, y: 48))
        p.addCurve(to: .init(x: 59, y: 35), control1: .init(x: 22, y: 33), control2: .init(x: 41, y: 29))
        p.addCurve(to: .init(x: 78, y: 44), control1: .init(x: 68, y: 38), control2: .init(x: 73, y: 40))
        p.addCurve(to: .init(x: 96, y: 50), control1: .init(x: 85, y: 42), control2: .init(x: 92, y: 45))
        p.addCurve(to: .init(x: 120, y: 37), control1: .init(x: 105, y: 48), control2: .init(x: 113, y: 43))
        p.addCurve(to: .init(x: 99, y: 55), control1: .init(x: 118, y: 45), control2: .init(x: 111, y: 52))
        p.addCurve(to: .init(x: 129, y: 49), control1: .init(x: 108, y: 55), control2: .init(x: 117, y: 54))
        p.addCurve(to: .init(x: 100, y: 60), control1: .init(x: 123, y: 58), control2: .init(x: 113, y: 61))
        p.addCurve(to: .init(x: 116, y: 75), control1: .init(x: 110, y: 63), control2: .init(x: 114, y: 69))
        p.addCurve(to: .init(x: 94, y: 65), control1: .init(x: 109, y: 69), control2: .init(x: 102, y: 67))
        p.addCurve(to: .init(x: 73, y: 64), control1: .init(x: 87, y: 69), control2: .init(x: 79, y: 69))
        p.addCurve(to: .init(x: 12, y: 57), control1: .init(x: 52, y: 77), control2: .init(x: 27, y: 73))
        p.addCurve(to: .init(x: 12, y: 48), control1: .init(x: 9, y: 54), control2: .init(x: 9, y: 51))
        p.closeSubpath()
        p.move(to: .init(x: 22, y: 52))
        p.addCurve(to: .init(x: 69, y: 48), control1: .init(x: 35, y: 43), control2: .init(x: 54, y: 42))
        p.addCurve(to: .init(x: 22, y: 52), control1: .init(x: 55, y: 39), control2: .init(x: 35, y: 40))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: 81, y: 50, width: 6, height: 6))
        let scale = min(rect.width, rect.height) / 132
        return p.applying(.init(scaleX: scale, y: scale).concatenating(.init(translationX: rect.midX - 69 * scale, y: rect.midY - 53 * scale)))
    }
}

struct CuttleMark: View {
    var size: CGFloat = 29

    var body: some View {
        CuttleSilhouette().fill(style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
