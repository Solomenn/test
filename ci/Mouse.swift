// 测试用：模拟鼠标
// 用法：Mouse release 0 0（松开所有修饰键）/ down x y / move x y / up x y / click x y / jclick x y dx dy（点一下，按着时滑动 dx、dy 点）/ hover x y / dclick x y / rclick x y / mclick x y / scroll x y 行数 / key 键码 0 0 / ctrl 键码 0 0（按住 ⌃ 再按这个键）/ chord 键码 0 0（按住 ⌃⌥ 再按这个键）/ cmd 键码 0 0（按住 ⌘ 再按这个键）/ cmdshift 键码 0 0（按住 ⌘⇧ 再按这个键）
// （x、y 以主屏幕左上角为原点；scroll 的行数为负是往下滚）
import CoreGraphics
import Foundation

@main
enum Main {
    static func main() {
        let a = CommandLine.arguments
        // type 文字：像键盘一样输入这段文字
        if a[1] == "type" {
            for ch in a[2] {
                let u = Array(String(ch).utf16)
                for down in [true, false] {
                    let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                    e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
                    e?.post(tap: .cghidEventTap)
                    usleep(30_000)
                }
            }
            return
        }
        let p = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
        func post(_ type: CGEventType) {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
        switch a[1] {
        case "down":
            post(.mouseMoved); usleep(150_000); post(.leftMouseDown)
        case "move":
            post(.leftMouseDragged)
        case "up":
            post(.leftMouseUp)
        case "click":
            post(.mouseMoved); usleep(150_000); post(.leftMouseDown); usleep(80_000); post(.leftMouseUp)
        case "jclick":
            // 点一下，但按下到松开之间鼠标滑动了 (dx, dy) 点：jclick x y dx dy
            post(.mouseMoved); usleep(150_000); post(.leftMouseDown); usleep(30_000)
            let dx = Double(a[4])!, dy = Double(a[5])!
            for i in 1...3 {
                let q = CGPoint(x: p.x + dx * Double(i) / 3, y: p.y + dy * Double(i) / 3)
                CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: q, mouseButton: .left)?.post(tap: .cghidEventTap)
                usleep(15_000)
            }
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: CGPoint(x: p.x + dx, y: p.y + dy), mouseButton: .left)?.post(tap: .cghidEventTap)
        case "dclick":
            post(.mouseMoved); usleep(150_000)
            for n in 1...2 {
                for t in [CGEventType.leftMouseDown, .leftMouseUp] {
                    let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
                    e?.setIntegerValueField(.mouseEventClickState, value: Int64(n))
                    e?.post(tap: .cghidEventTap)
                    usleep(40_000)
                }
            }
        case "dclick2":
            // 双击，但不标"第一下/第二下"，两下相隔 0.15 秒（模拟系统给的标记丢了的情况）
            post(.mouseMoved); usleep(150_000)
            for _ in 1...2 { post(.leftMouseDown); usleep(40_000); post(.leftMouseUp); usleep(150_000) }
        case "hover":
            post(.mouseMoved)
        case "rclick":
            func postR(_ type: CGEventType) {
                CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .right)?.post(tap: .cghidEventTap)
            }
            post(.mouseMoved); usleep(150_000); postR(.rightMouseDown); usleep(80_000); postR(.rightMouseUp)
        case "mclick":
            func postM(_ type: CGEventType) {
                CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .center)?.post(tap: .cghidEventTap)
            }
            post(.mouseMoved); usleep(150_000); postM(.otherMouseDown); usleep(80_000); postM(.otherMouseUp)
        case "scroll":
            post(.mouseMoved); usleep(150_000)
            let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: Int32(a[4])!, wheel2: 0, wheel3: 0)
            e?.location = p
            e?.post(tap: .cghidEventTap)
        case "key":
            let code = CGKeyCode(a[2])!
            CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
            usleep(50_000)
            CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
        case "cmd", "cmdshift", "ctrl", "chord":
            // 先按下修饰键，再按这个键，最后松开修饰键；不发"松开"的话，系统会一直以为修饰键还按着，之后打的字都会变成快捷键
            //   cmd：⌘    cmdshift：⌘⇧    ctrl：⌃    chord：⌃⌥
            let code = CGKeyCode(a[2])!
            let mods: [(CGKeyCode, CGEventFlags)] = ["cmd": [(55, .maskCommand)], "cmdshift": [(55, .maskCommand), (56, .maskShift)],
                                                    "ctrl": [(59, .maskControl)], "chord": [(59, .maskControl), (58, .maskAlternate)]][a[1]]!
            var flags: CGEventFlags = []
            for (m, f) in mods {
                flags.insert(f)
                let e = CGEvent(keyboardEventSource: nil, virtualKey: m, keyDown: true)
                e?.type = .flagsChanged
                e?.flags = flags
                e?.post(tap: .cghidEventTap)
                usleep(30_000)
            }
            var keyFlags = flags
            // 方向键（键码 123 到 126）：真键盘按下时还带着 fn 和数字键盘两个标记，照样带上
            if (123...126).contains(code) { keyFlags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
                e?.flags = keyFlags
                e?.post(tap: .cghidEventTap)
                usleep(50_000)
            }
            for (m, f) in mods.reversed() {
                flags.remove(f)
                let e = CGEvent(keyboardEventSource: nil, virtualKey: m, keyDown: false)
                e?.type = .flagsChanged
                e?.flags = flags
                e?.post(tap: .cghidEventTap)
                usleep(30_000)
            }
        case "release":
            // 把 ⌘ ⇧ ⌥ ⌃ 都发一次"松开"，清掉之前留下的"还按着"
            for m: CGKeyCode in [55, 56, 58, 59] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: m, keyDown: false)
                e?.type = .flagsChanged
                e?.flags = []
                e?.post(tap: .cghidEventTap)
                usleep(30_000)
            }
        default:
            break
        }
        usleep(60_000)
    }
}
