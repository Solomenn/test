// 测试用：打开 1 个或几个普通窗口，把每个窗口左上角红色 × 的中心点按打开顺序一行一个写进 /tmp/标题-close.txt（主屏幕左上角为原点）
// 用法：TestWin 标题 x y [窗口个数，默认 1]（x、y 是第 1 个窗口的左下角，以主屏幕左下角为原点；之后每个窗口往右下错开 60）
// 窗口被关掉后这个程序不会自己退出，所以进程还在 = 只关了窗口，进程没了 = 应用被退出
import Cocoa

@main
@MainActor
enum Main {
    static var windows: [NSWindow] = []

    static func main() {
        let a = CommandLine.arguments
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let count = a.count > 4 ? Int(a[4])! : 1
        let screenH = NSScreen.screens[0].frame.height
        var lines: [String] = []
        for i in 0..<count {
            let w = NSWindow(contentRect: NSRect(x: Double(a[2])! + Double(60 * i), y: Double(a[3])! - Double(60 * i), width: 420, height: 260),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
            w.title = count == 1 ? a[1] : "\(a[1]) \(i + 1)"
            w.isReleasedWhenClosed = false
            w.makeKeyAndOrderFront(nil)
            windows.append(w)
            let b = w.standardWindowButton(.closeButton)!
            let r = w.convertToScreen(b.convert(b.bounds, to: nil))
            lines.append("\(Int(r.midX)) \(Int(screenH - r.midY))")
        }
        app.activate(ignoringOtherApps: true)
        try? lines.joined(separator: "\n").write(toFile: "/tmp/\(a[1])-close.txt", atomically: true, encoding: .utf8)
        app.run()
    }
}
