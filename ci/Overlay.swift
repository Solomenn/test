// 测试用：模拟一个后台小工具（没有程序坞图标）在每块屏幕上铺一层看不见的透明窗口，放在所有普通窗口上面，鼠标点得穿
// 用法：Overlay &（一直开着，测试完 kill 掉）
import AppKit

@main
enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        var windows: [NSWindow] = []
        for s in NSScreen.screens {
            let w = NSWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .stationary]
            w.setFrame(s.frame, display: true)
            w.orderFrontRegardless()
            windows.append(w)
        }
        withExtendedLifetime(windows) { app.run() }
    }
}
