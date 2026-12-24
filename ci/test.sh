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
( bash ci/build.sh > "$S/build27.txt" 2>&1; echo "rc $?" >> "$S/build27.txt" ) & B=$!
quit; grant; start new 20; shot 10-blank
ui() { osascript -e "tell application \"System Events\" to tell process \"cardinal\" to $1"; sleep 2; }
ui 'get {position, size} of window 1'
ui 'get entire contents of window 1' | head -c 1500; echo
W=$(swift -e 'import CoreGraphics; for w in CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as! [[String:Any]] { if (w["kCGWindowOwnerName"] as? String)?.lowercased() == "cardinal" { print(w["kCGWindowNumber"]!, w["kCGWindowBounds"]!, w["kCGWindowLayer"]!, w["kCGWindowIsOnscreen"] ?? "off", w["kCGWindowAlpha"]!) } }'); echo "$W"
ps aux | grep -iE "webkit|cardinal" | grep -v grep
ui 'set size of window 1 to {900, 560}'; shot 11-resized
key 53; osascript -e 'tell application "System Events" to keystroke space using {command down, shift down}'; sleep 3; shot 12-hide-show
osascript -e 'tell application "Finder" to activate'; sleep 2; osascript -e 'tell application "Cardinal" to activate'; sleep 2; shot 13-refocus
quit
echo '<h1 style="color:red">SAFARI OK</h1>' > /tmp/a.html; open -a Safari /tmp/a.html; sleep 12; shot 14-safari; pkill Safari
cat > /tmp/w.swift <<'S'
import AppKit; import WebKit
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let hidden = CommandLine.arguments.contains("hidden")
let w = NSWindow(contentRect: NSRect(x: 100, y: 200, width: 600, height: 300), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
let v = WKWebView(frame: w.contentView!.bounds); v.autoresizingMask = [.width, .height]
w.contentView!.addSubview(v); v.loadHTMLString("<h1 style='color:blue'>WKWEBVIEW \(hidden ? "hidden first" : "shown first")</h1>", baseURL: nil)
if hidden { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { w.makeKeyAndOrderFront(nil) } } else { w.makeKeyAndOrderFront(nil) }
app.activate(ignoringOtherApps: true); app.run()
S
swiftc -o /tmp/w /tmp/w.swift; /tmp/w & sleep 8; shot 15-plain-webview; kill %2 2>/dev/null; pkill -x w; /tmp/w hidden & sleep 10; shot 16-hidden-webview; pkill -x w
wait $B; tail -3 "$S/build27.txt"
