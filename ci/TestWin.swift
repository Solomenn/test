// 测试用：打开一个普通窗口，把它左上角红色 × 的中心点写进 /tmp/标题-close.txt（主屏幕左上角为原点）
// 用法：TestWin 标题 x y（x、y 是窗口左下角，以主屏幕左下角为原点）
// 窗口被关掉后这个程序不会自己退出，所以进程还在 = 只关了窗口，进程没了 = 应用被退出
import Cocoa

@main
@MainActor
enum Main {
    static var window: NSWindow?

    static func main() {
        let a = CommandLine.arguments
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let w = NSWindow(contentRect: NSRect(x: Double(a[2])!, y: Double(a[3])!, width: 420, height: 260),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        w.title = a[1]
        w.makeKeyAndOrderFront(nil)
        window = w
        app.activate(ignoringOtherApps: true)
        let b = w.standardWindowButton(.closeButton)!
        let r = w.convertToScreen(b.convert(b.bounds, to: nil))
        let screenH = NSScreen.screens[0].frame.height
        try? "\(Int(r.midX)) \(Int(screenH - r.midY))".write(toFile: "/tmp/\(a[1])-close.txt", atomically: true, encoding: .utf8)
        app.run()
    }
}
