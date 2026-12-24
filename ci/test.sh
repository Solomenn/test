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
( export CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_DEBUG=1 CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_STRIP=none; bash ci/build.sh > "$S/build27.txt" 2>&1; echo "rc $?" >> "$S/build27.txt" ) & B=$!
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
quit; hdiutil attach -quiet -nobrowse -mountpoint /tmp/off /tmp/off.dmg; rm -rf /Applications/Cardinal.app; ditto /tmp/off/Cardinal.app /Applications/Cardinal.app; hdiutil detach /tmp/off
prep; zh official 60; typ zzgamelife; key 125; shot 30-official; quit
for v in bad new; do
  if [ $v = bad ]; then CARDINAL_ZIP=/tmp/bad.zip bash install.sh; else bash install.sh; fi; sleep 3; quit; prep
  zh $v 50; typ zzgamelife; key 125; shot 31-$v; quit
done
wait $B; tail -3 "$S/build27.txt"
if [ -f build/Cardinal.zip ]; then CARDINAL_ZIP=$ROOT/build/Cardinal.zip bash install.sh; sleep 3; quit; prep; zh motion 50; typ zzgamelife; key 125; shot 32-motion; key 125; shot 33-motion-down; quit; cp build/Cardinal.zip "$S/"; fi
