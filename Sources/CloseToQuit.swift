// CloseToQuit：点应用最后一个窗口左上角的红色 ×，就把这个应用整个退出（和按 ⌘Q 一样，没保存的文档照常会问要不要保存）
//
// 运行过程（按时间顺序）：
// 1. 启动后在菜单栏放一个 × 图标，菜单里有"启用""开机启动""退出"三项。
// 2. 没有"辅助功能"权限时：弹出系统的授权提示，之后每秒检查一次，拿到权限后进入第 3 步。
// 3. 监听全局的鼠标左键按下和松开（只听，不拦，鼠标事件照常传给被点的应用）。
// 4. 鼠标按下时：问系统"鼠标下面是哪个界面元素"。
//    这个元素是某个普通窗口自己的关闭按钮吗？
//    - 不是（标签页上的 ×、对话框、浮动面板、别的按钮）→ 什么也不做。
//    - 是 → 再数这个应用现在开着几个带 × 的普通窗口（最小化到程序坞的也算）：
//      - 只有 1 个（就是要关的这个）→ 记下这个应用的进程号和关闭按钮在屏幕上的位置，等松开。
//      - 2 个及以上 → 什么也不做，× 照常只关这一个窗口。
//      例：Anki 开着主窗口和浏览窗口，点浏览窗口的 × → 只关浏览窗口；再点主窗口的 × → Anki 退出。
//      例：微信开着主窗口和看图小窗，点看图小窗的 × → 只关看图小窗。
// 5. 鼠标松开时：松开的位置还在第 4 步记下的关闭按钮上吗？
//    - 在 → 窗口照常被关掉，0.3 秒后让这个应用退出。
//    - 不在（按下后把鼠标拖开再松开，系统也不会关窗口）→ 什么也不做。
// 例：点 Safari 窗口的 × → Safari 的窗口关掉 → 0.3 秒后 Safari 退出。
// 访达（Finder）和 CloseToQuit 自己不会被退出。
import ApplicationServices
import Cocoa
import ServiceManagement

@main
@MainActor
final class CloseToQuit: NSObject, NSApplicationDelegate {
    static let shared = CloseToQuit()

    // 点了 × 也不退出的应用
    let keepRunning: Set<String> = ["com.apple.finder"]

    var statusItem: NSStatusItem!
    var tap: CFMachPort?
    // 第 4 步记下的：被按下的关闭按钮属于哪个进程、按钮在屏幕上的范围（左上角为原点）
    var pressed: (pid: pid_t, frame: CGRect)?

    // "启用"开关，存在系统的偏好设置里，默认打开
    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "enabled") }
    }

    static func main() {
        let app = NSApplication.shared
        app.delegate = shared
        app.setActivationPolicy(.accessory)  // 不在程序坞里出现
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "xmark.circle", accessibilityDescription: "CloseToQuit")
        rebuildMenu()

        // 第 2 步：没有权限就弹出授权提示，拿到权限后再开始监听鼠标
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) {
            startListening()
        } else {
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
                MainActor.assumeIsolated {
                    if AXIsProcessTrusted() {
                        timer.invalidate()
                        CloseToQuit.shared.startListening()
                        CloseToQuit.shared.rebuildMenu()
                    }
                }
            }
        }
    }

    // 菜单栏 × 图标点开后的菜单
    func rebuildMenu() {
        let menu = NSMenu()
        if !AXIsProcessTrusted() {
            menu.addItem(NSMenuItem(title: "需要辅助功能权限，点这里打开设置…", action: #selector(openSettings), keyEquivalent: ""))
            menu.addItem(.separator())
        }
        let on = NSMenuItem(title: "启用", action: #selector(toggleEnabled), keyEquivalent: "")
        on.state = enabled ? .on : .off
        menu.addItem(on)
        let login = NSMenuItem(title: "开机启动", action: #selector(toggleLogin), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 CloseToQuit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = menu
        statusItem.button?.appearsDisabled = !enabled
    }

    @objc func toggleEnabled() {
        enabled.toggle()
        rebuildMenu()
    }

    @objc func toggleLogin() {
        if SMAppService.mainApp.status == .enabled {
            try? SMAppService.mainApp.unregister()
        } else {
            try? SMAppService.mainApp.register()
        }
        rebuildMenu()
    }

    @objc func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // 第 3 步：在系统里挂一个只听不拦的鼠标监听，左键按下、松开时调用 handle
    func startListening() {
        guard tap == nil else { return }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue)
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, _ in
                // 系统把监听调用放在主线程上
                MainActor.assumeIsolated { CloseToQuit.shared.handle(type, event) }
                return Unmanaged.passUnretained(event)
            }, userInfo: nil)
        guard let tap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func handle(_ type: CGEventType, _ event: CGEvent) {
        // 监听因为超时或用户输入被系统停掉时，重新打开
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard enabled else { pressed = nil; return }
        let point = event.location  // 鼠标位置，主屏幕左上角为原点
        if type == .leftMouseDown {
            pressed = closeButton(at: point)  // 第 4 步
        } else if type == .leftMouseUp, let p = pressed {
            pressed = nil
            if p.frame.insetBy(dx: -2, dy: -2).contains(point) { quit(p.pid) }  // 第 5 步
        }
    }

    // 第 4 步：鼠标下面的元素是某个普通窗口自己的关闭按钮、并且这个窗口是它的应用里唯一一个带 × 的普通窗口时，
    // 返回这个应用的进程号和关闭按钮在屏幕上的范围；否则返回 nil
    func closeButton(at point: CGPoint) -> (pid: pid_t, frame: CGRect)? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
              let button = hit,
              attr(button, kAXSubroleAttribute) as? String == kAXCloseButtonSubrole,
              let windowRef = attr(button, kAXWindowAttribute), CFGetTypeID(windowRef) == AXUIElementGetTypeID()
        else { return nil }
        let window = windowRef as! AXUIElement
        // 窗口记录的关闭按钮就是被按下的这个元素，并且窗口是普通窗口（不是对话框、浮动面板）
        guard let own = attr(window, kAXCloseButtonAttribute), CFEqual(own, button),
              attr(window, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
        else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(button, &pid)
        guard closableWindowCount(pid) <= 1 else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        if let v = attr(button, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
        if let v = attr(button, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
        return (pid, CGRect(origin: origin, size: size))
    }

    // 数进程号为 pid 的应用开着几个带 × 的普通窗口（最小化到程序坞的也算）
    func closableWindowCount(_ pid: pid_t) -> Int {
        guard let windows = attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] else { return 0 }
        return windows.filter {
            attr($0, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole && attr($0, kAXCloseButtonAttribute) != nil
        }.count
    }

    func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    // 第 5 步：0.3 秒后让进程号为 pid 的应用退出（和在这个应用里按 ⌘Q 一样）
    func quit(_ pid: pid_t) {
        guard pid != getpid(), let app = NSRunningApplication(processIdentifier: pid),
              !keepRunning.contains(app.bundleIdentifier ?? "")
        else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { app.terminate() }
    }
}
