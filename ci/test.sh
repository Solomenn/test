#!/bin/bash
# macOS 27：查 Cardinal 窗口为什么空白
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep 0.6; }
typ() { osascript -e "tell application \"System Events\" to keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
start() { /Applications/Cardinal.app/Contents/MacOS/cardinal > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
cat > /tmp/w2.swift <<'S'
import AppKit; import WebKit
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let mode = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "plain"
let c = WKWebViewConfiguration()
func off(_ k: String) { let s = NSSelectorFromString("_set\(k):"); print(k, c.preferences.responds(to: s)); if c.preferences.responds(to: s) { typealias F = @convention(c) (AnyObject, Selector, Bool) -> Void; unsafeBitCast(c.preferences.method(for: s), to: F.self)(c.preferences, s, false) } }
if mode == "domonly" { off("UseGPUProcessForDOMRenderingEnabled") }
let w = NSWindow(contentRect: NSRect(x: 100, y: 200, width: 600, height: 300), styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
let v = WKWebView(frame: w.contentView!.bounds, configuration: c); w.contentView!.addSubview(v)
v.loadHTMLString("<h1 style='color:blue'>\(mode)</h1><script>window.n=0;(function f(){window.n++;requestAnimationFrame(f)})()</script>", baseURL: nil)
if mode.hasPrefix("late") { DispatchQueue.main.async { off("UseGPUProcessForDOMRenderingEnabled"); if mode == "latereload" { v.loadHTMLString("<h1 style='color:blue'>latereload</h1>", baseURL: nil) } } }
w.makeKeyAndOrderFront(nil); app.activate(ignoringOtherApps: true)
DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
  print(mode, "occlusion visible", w.occlusionState.contains(.visible))
  v.evaluateJavaScript("document.visibilityState+' raf='+window.n+' focus='+document.hasFocus()") { r, e in print(mode, r ?? "", e ?? "") 
    v.takeSnapshot(with: nil) { i, e in print(mode, "snapshot", i?.size ?? "nil", e ?? ""); if let i, let t = i.tiffRepresentation { try? NSBitmapImageRep(data: t)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }; fflush(stdout) } } }
app.run()
S
swiftc -o /tmp/w2 /tmp/w2.swift 2>&1 | grep error
run() { "$@" & sleep 9; shot "$N"; ps aux | grep -c "[W]ebKit.GPU"; pkill -x w2; sleep 1; }
N=23-domonly; run /tmp/w2 domonly $S/x.png
N=24-late; run /tmp/w2 late $S/x.png
N=25-latereload; run /tmp/w2 latereload $S/x.png
rm -f $S/x.png
D=$(ls src-cardinal/cardinal/src-tauri/target/release/deps/libserde_derive-*.dylib | head -1); codesign -dv $D; otool -l $D | grep -A5 LC_BUILD; python3 -c "import ctypes,sys; ctypes.CDLL(sys.argv[1])" $PWD/$D 2>&1 | tail -3
