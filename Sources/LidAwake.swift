// LidAwake（合盖不睡）：点一下菜单栏图标，在"合盖不睡"和"正常睡眠"之间切换
//
// 运行过程（按时间顺序）：
// 1. 启动后在菜单栏放一个图标，图标显示这台 Mac 现在的睡眠设置：
//    - 太阳 → 合盖不睡：合上盖子，程序照样运行
//    - 月亮 → 正常睡眠：合上盖子，Mac 就睡眠
// 2. 左键点图标：install.sh 写的免密码规则（/etc/sudoers.d/lidawake）在不在？
//    - 在 → 直接改掉睡眠设置，图标跟着换
//    - 不在 → 系统弹出密码框：输入开机密码，设置就改掉；点"取消"，设置和图标都不变
// 3. 右键点图标：出现菜单，有"开机启动""退出"两项。
// 4. 每 2 秒读一次系统里的睡眠设置。在终端里用 pmset 命令改了设置，图标也会跟着换。
// 退出这个程序不会改睡眠设置：退出时是"合盖不睡"，退出后仍然是"合盖不睡"。
import Cocoa
import IOKit
import ServiceManagement

@main
@MainActor
final class LidAwake: NSObject, NSApplicationDelegate {
    static let shared = LidAwake()
    var statusItem: NSStatusItem!

    static func main() {
        let app = NSApplication.shared
        app.delegate = shared
        app.setActivationPolicy(.accessory)  // 不在程序坞里出现
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        showState()
        let timer = Timer(timeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { LidAwake.shared.showState() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
    }

    // 读系统现在的睡眠设置：true 是合盖不睡，false 是正常睡眠
    // 读到的和终端里 pmset -g 显示的 SleepDisabled 是同一个值；从来没改过时系统里没有这个值，按正常睡眠算
    func sleepDisabled() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? NSNumber)?.boolValue ?? false
    }

    // 按系统现在的睡眠设置换图标
    func showState() {
        let awake = sleepDisabled()
        let text = awake ? "合盖不睡" : "正常睡眠"
        guard let button = statusItem.button, button.toolTip != text else { return }
        button.image = NSImage(systemSymbolName: awake ? "sun.max.fill" : "moon.zzz", accessibilityDescription: text)
        button.toolTip = text
    }

    @objc func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu() } else { toggle() }
    }

    // 左键：把睡眠设置换成另一种。改这个设置要管理员权限：
    // 先用免密码规则改；规则不在、没改成时，再让系统弹出密码框
    func toggle() {
        let awake = sleepDisabled()
        if setWithoutPassword(!awake) { showState(); return }
        let prompt = awake ? "恢复成：合上盖子就睡眠。" : "改成：合上盖子也不睡眠。"
        let source = """
            do shell script "/usr/bin/pmset -a disablesleep \(awake ? 0 : 1)" \
            with prompt "\(prompt)" with administrator privileges
            """
        NSApp.activate()
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        showState()
        // -128 是用户点了"取消"，不用提示；别的错误把系统给的原因显示出来
        if let error, error[NSAppleScript.errorNumber] as? Int != -128 {
            let alert = NSAlert()
            alert.messageText = "没有改成功"
            alert.informativeText = error[NSAppleScript.errorMessage] as? String ?? ""
            alert.runModal()
        }
    }

    // 用免密码规则改睡眠设置：disabled 是 true 就改成合盖不睡，是 false 就恢复正常睡眠
    // 返回 true 表示改成了；规则不在时 sudo -n 不会问密码，直接失败，返回 false
    func setWithoutPassword(_ disabled: Bool) -> Bool {
        let sudo = Process()
        sudo.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        sudo.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"]
        sudo.standardOutput = FileHandle.nullDevice
        sudo.standardError = FileHandle.nullDevice
        do { try sudo.run() } catch { return false }
        sudo.waitUntilExit()
        return sudo.terminationStatus == 0
    }

    // 右键：菜单
    func showMenu() {
        let menu = NSMenu()
        let login = NSMenuItem(title: "开机启动", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil  // 菜单关掉后拿走，下次左键才会切换而不是弹菜单
    }

    @objc func toggleLogin() {
        if SMAppService.mainApp.status == .enabled {
            try? SMAppService.mainApp.unregister()
        } else {
            try? SMAppService.mainApp.register()
        }
    }
}
