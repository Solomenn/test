#!/bin/bash
# macos-26：编译、用安装脚本装好，再把改过的操作逐个做一遍并截图
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
fast() { osascript -e "tell application \"System Events\"" -e "$1" -e "end tell"; }
key() { fast "key code $1"; sleep 0.6; }
typ() { fast "keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
zh() { /Applications/Cardinal.app/Contents/MacOS/cardinal -AppleLanguages "(zh-Hans-CN)" -AppleLocale zh_CN > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
mkdir -p ~/Library/Safari ~/Documents/t; for n in a b c; do echo "hello $n" > ~/Documents/t/qqgame-$n.txt; done
[ -f build/Cardinal.zip ] || { bash ci/build.sh > "$S/build.txt" 2>&1; tail -3 "$S/build.txt"; }
cp build/Cardinal.zip "$S/"; shasum -a 256 build/Cardinal.zip
CARDINAL_ZIP=$ROOT/build/Cardinal.zip bash install.sh; sleep 3; quit; grant; zh run 60; shot 70-open
typ qqgame; key 125; key 125; shot 71-selected
for i in 1 2 3 4 5 6; do osascript -e 'tell application "System Events" to key code 126'; done; sleep 0.5; shot 71b-up-to-search; key 125; key 125
fast 'keystroke "c" using {command down, shift down}'; sleep 0.6; echo "复制路径得到：$(pbpaste)"
fast 'keystroke "c" using command down'; sleep 0.6; osascript -e 'clipboard info' | head -c 300; echo
key 36; sleep 4; shot 72-enter-opened; osascript -e 'quit app "TextEdit"'; sleep 1; osascript -e 'tell application "Cardinal" to activate'; sleep 1
fast 'keystroke "," using command down'; sleep 1.2; fast 'keystroke "xyz"'; key 125; shot 73-settings; key 53; sleep 1; shot 74-closed
# 选中文件后直接打字；再切到拼音输入法打一遍
fast 'keystroke "f" using command down'; sleep 0.4; typ qqga; key 125; key 125; typ me; shot 77-type-after-select
cat > /tmp/ime.swift <<'S'
import Carbon
let f = [kTISPropertyInputSourceID as String: CommandLine.arguments[1]] as CFDictionary
for s in TISCreateInputSourceList(f, true).takeRetainedValue() as! [TISInputSource] { print(TISEnableInputSource(s), TISSelectInputSource(s)) }
S
swiftc -o /tmp/ime /tmp/ime.swift 2>&1 | grep error; /tmp/ime com.apple.inputmethod.SCIM; /tmp/ime com.apple.inputmethod.SCIM.ITABC; sleep 2
osascript -e 'tell application "Cardinal" to activate'; sleep 1; key 125; key 125; shot 78a-selected; fast 'keystroke "ni"'; sleep 1.5; shot 78b-pinyin; key 49; sleep 2; shot 78c-committed
/tmp/ime com.apple.keylayout.ABC; sleep 1
fast 'keystroke "f" using command down'; sleep 0.5; key 51; sleep 3; shot 75-empty
key 53; sleep 1; fast 'keystroke space using {command down, shift down}'; sleep 1.5; shot 76-shown
quit
