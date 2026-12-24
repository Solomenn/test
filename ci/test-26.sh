#!/bin/bash
# macos-26：编译好的动画版，打字、按方向键、开关设置、收起再弹出，全程录屏
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep 0.6; }
typ() { osascript -e "tell application \"System Events\" to keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
start() { /Applications/Cardinal.app/Contents/MacOS/cardinal > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
mkdir -p ~/Documents/t; for n in GameLife.app GameLife.icns gallery.txt game-notes.md garden.jpg gamelife-1.png gamelife-2.png gate.txt game-save.json; do echo 1 > ~/Documents/t/zz$n; done
tail -3 "$S/build.txt"
CARDINAL_ZIP=$ROOT/build/Cardinal.zip bash install.sh; sleep 6; quit; grant
/Applications/Cardinal.app/Contents/MacOS/cardinal -AppleLanguages "(zh-Hans-CN)" -AppleLocale zh_CN > "$S/new.log" 2>&1 & sleep 60
osascript -e 'tell application "Cardinal" to activate'; sleep 1; shot 01-open
fast() { osascript -e "tell application \"System Events\"" -e "$1" -e "end tell"; }
fast 'keystroke "zzga"'; sleep 2; shot 02-search
( screencapture -v -V 16 "$S/motion.mov" ) & sleep 3
fast 'keystroke "me"'; sleep 1.2; fast 'keystroke "l"'; sleep 1.2
fast 'key code 125'; sleep 0.6; fast 'key code 125'; sleep 0.6; fast 'key code 125'; sleep 0.6; fast 'key code 126'; sleep 0.6
fast 'keystroke "," using command down'; sleep 1; fast 'key code 53'; sleep 1
fast 'key code 53'; sleep 1; fast 'keystroke space using {command down, shift down}'; sleep 1
wait %2; ls -la "$S"; shot 03-end
quit
