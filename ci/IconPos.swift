// 测试用：打印进程号为参数 1 的应用的菜单栏图标的中心位置（主屏幕左上角为原点）
import ApplicationServices
import Foundation

@main
enum Main {
    static func main() {
        func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
        }
        let app = AXUIElementCreateApplication(pid_t(CommandLine.arguments[1])!)
        guard let bar = attr(app, "AXExtrasMenuBar"),
              let item = (attr(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement])?.first,
              let p = attr(item, kAXPositionAttribute), let s = attr(item, kAXSizeAttribute)
        else { print("没找到"); exit(1) }
        var o = CGPoint.zero, z = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &o)
        AXValueGetValue(s as! AXValue, .cgSize, &z)
        print(Int(o.x + z.width / 2), Int(o.y + z.height / 2))
    }
}
