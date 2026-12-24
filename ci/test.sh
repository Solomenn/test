#!/bin/bash
# 先装官方 0.1.23 用一遍，再换成新版，打字、按方向键，每一步截图
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep 0.6; }
typ() { osascript -e "tell application \"System Events\" to keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
start() { /Applications/Cardinal.app/Contents/MacOS/cardinal > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
mkdir -p ~/Documents/t ~/Library/Safari; for i in 1 2 3 4 5; do echo $i > ~/Documents/t/zzgamelife-$i.txt; done
CARDINAL_ZIP=$ROOT/ci/bad.zip bash install.sh; sleep 10; shot 20-bad-no-permission; quit; grant; start bad 20; shot 21-bad; quit
log show --last 2m --predicate 'process == "cardinal" OR process CONTAINS "WebContent"' --style compact 2>/dev/null | tail -150 > $S/badlog.txt
gh release view cardinal-build >/dev/null 2>&1 && gh release upload cardinal-build build/Cardinal.zip --clobber || gh release create cardinal-build build/Cardinal.zip --target cardinal-build --latest=false --title "Cardinal（最新源码编译版）" --notes "Cardinal 作者 2026-12-10 的源码（cardisoft/cardinal b3ab9da，MIT 许可），在 macos-26 上编译，适用于 Apple 芯片。搜索框里按向下键可以直接选中第一个文件。"
sleep 5
curl -fsSL https://raw.githubusercontent.com/Solomenn/test/cardinal-build/install.sh | bash; sleep 8; shot 30-installed; quit; grant
open /Applications/Cardinal.app; sleep 50; shot 31-opened
key 53; shot 32-hidden
osascript -e 'tell application "Finder" to activate' -e 'tell application "System Events" to keystroke space using {command down, shift down}'; sleep 2; shot 33-hotkey
typ zzgamelife; key 125; shot 34-down
quit; open /Applications/Cardinal.app; sleep 12; typ zzgamelife; key 125; shot 35-second-open
shasum -a 256 build/Cardinal.zip; codesign -dv /Applications/Cardinal.app
quit
