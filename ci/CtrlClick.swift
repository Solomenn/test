// 检查用：按住 Control 在 x y 处点左键
import CoreGraphics
import Foundation
@main enum Main {
    static func main() {
        let a = CommandLine.arguments, p = CGPoint(x: Double(a[1])!, y: Double(a[2])!)
        for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
            let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
            e?.flags = .maskControl; e?.post(tap: .cghidEventTap); usleep(150_000)
        }
    }
}
