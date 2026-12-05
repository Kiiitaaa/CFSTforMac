import AppKit
import SwiftUI

/// 簡約幾何「斜角 C + 閃電」標誌（無雲朵外框，專為選單列與徽章設計）
struct CFSTLogoSymbolShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100.0
        let ox = rect.midX - 50.0 * s
        let oy = rect.midY - 50.0 * s

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * s, y: oy + y * s)
        }

        func arcPoint(radius: CGFloat, degrees: CGFloat) -> CGPoint {
            let rad = degrees * .pi / 180.0
            return pt(50.0 + radius * cos(rad), 50.0 + radius * sin(rad))
        }

        var path = Path()

        let outerR: CGFloat = 45.0
        let innerR: CGFloat = 27.0

        // 外圈弧線（由右上 -26° 繞過左側 -180° 至右下 -334°）
        let outerStartDeg: CGFloat = -26.0
        let outerEndDeg: CGFloat = -334.0
        let steps = 72
        path.move(to: arcPoint(radius: outerR, degrees: outerStartDeg))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let deg = outerStartDeg + (outerEndDeg - outerStartDeg) * t
            path.addLine(to: arcPoint(radius: outerR, degrees: deg))
        }

        // 內圈弧線（由右下 -316° 繞回右上 -44°，形成斜角切口）
        let innerStartDeg: CGFloat = -316.0
        let innerEndDeg: CGFloat = -44.0
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let deg = innerStartDeg + (innerEndDeg - innerStartDeg) * t
            path.addLine(to: arcPoint(radius: innerR, degrees: deg))
        }
        path.closeSubpath()

        // 置中閃電
        path.move(to: pt(55, 27))
        path.addLine(to: pt(38, 52))
        path.addLine(to: pt(49, 52))
        path.addLine(to: pt(45, 73))
        path.addLine(to: pt(62, 48))
        path.addLine(to: pt(51, 48))
        path.closeSubpath()

        return path
    }
}

/// 產出原生 macOS 選單列 Template 圖示（自動適應淺色／深色選單列）
enum CFSTMenuBarIcon {
    @MainActor
    static func templateImage(isRunning: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { bounds in
            let insetBounds = bounds.insetBy(dx: 1.0, dy: 1.0)
            let swiftPath = CFSTLogoSymbolShape().path(in: insetBounds)
            let cgPath = swiftPath.cgPath

            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            ctx.addPath(cgPath)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()

            if isRunning {
                // 測速進行中於右下角加上微小實心圓點提示
                let dotRect = CGRect(x: bounds.maxX - 4.5, y: bounds.maxY - 4.5, width: 3.5, height: 3.5)
                ctx.fillEllipse(in: dotRect)
            }
            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
