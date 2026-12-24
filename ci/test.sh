#!/bin/bash
# macOS 27：测试时关掉网页的显卡加速（测试机是虚拟机，不关就全白），看 Cardinal 各版本的真实画面
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep 0.6; }
typ() { osascript -e "tell application \"System Events\" to keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
start() { /Applications/Cardinal.app/Contents/MacOS/cardinal > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
cat > /tmp/noaccel.m <<'S'
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
static id (*orig)(id, SEL, CGRect, WKWebViewConfiguration *);
static id hook(id s, SEL c, CGRect f, WKWebViewConfiguration *cfg) { ((void (*)(id, SEL, BOOL))objc_msgSend)(cfg.preferences, sel_registerName("_setAcceleratedDrawingEnabled:"), NO); return orig(s, c, f, cfg); }
__attribute__((constructor)) static void go(void) { Method m = class_getInstanceMethod(WKWebView.class, @selector(initWithFrame:configuration:)); orig = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)hook); }
S
sed -i '' 's/#import <objc\/runtime.h>/#import <objc\/runtime.h>\n#import <objc\/message.h>/' /tmp/noaccel.m
clang -dynamiclib -fobjc-arc -framework WebKit -framework Foundation -o /tmp/noaccel.dylib /tmp/noaccel.m
prep() { codesign -f -s - /Applications/Cardinal.app; grant; }
zh() { DYLD_INSERT_LIBRARIES=/tmp/noaccel.dylib /Applications/Cardinal.app/Contents/MacOS/cardinal -AppleLanguages "(zh-Hans-CN)" -AppleLocale zh_CN > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
for n in GameLife.app GameLife.icns gallery.txt game-notes.md garden.jpg gamelife-1.png gamelife-2.png gate.txt game-save.json; do echo 1 > ~/Documents/t/qq$n; done
CARDINAL_ZIP=$ROOT/build/Cardinal.zip bash install.sh; sleep 3; quit; prep
fast() { osascript -e "tell application \"System Events\"" -e "$1" -e "end tell"; }
zh motion 50; fast 'keystroke "qqga"'; sleep 2; shot 40-search
( screencapture -v -V 18 "$S/motion.mov" < /dev/null ) & V=$!; sleep 3
fast 'keystroke "m"'; sleep 1.2; fast 'key code 51'; sleep 1.2; fast 'keystroke "me"'; sleep 1.2
for k in 125 125 125 126; do fast "key code $k"; sleep 0.6; done
fast 'keystroke "," using command down'; sleep 1; fast 'key code 53'; sleep 1
fast 'key code 53'; sleep 1.2; fast 'keystroke space using {command down, shift down}'; sleep 1.2
wait $V; shot 41-end; ls -la "$S"; quit
chmod 000 ~/Library/Safari; mv ~/Library/Containers/com.apple.stocks /tmp/stocks; zh denied 12; shot 42-no-permission; quit; chmod 755 ~/Library/Safari
shasum -a 256 build/Cardinal.zip
