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
quit; rm -rf /Applications/Cardinal.app
curl -fsSL -o /tmp/off.dmg https://github.com/cardisoft/cardinal/releases/download/v0.1.23/Cardinal_0.1.23_aarch64.dmg
hdiutil attach -quiet -nobrowse -mountpoint /tmp/off /tmp/off.dmg; ditto /tmp/off/Cardinal.app /Applications/Cardinal.app; hdiutil detach /tmp/off
grant; start official 60; shot 01-official; typ zzgamelife; shot 02-official-search; key 125; shot 03-official-down
quit
CARDINAL_ZIP=$ROOT/build/Cardinal.zip bash install.sh; sleep 8; shot 04-new-no-permission
quit; grant; start new 60; shot 05-new
typ zzgamelife; shot 06-new-search
key 125; shot 07-down1; key 125; shot 08-down2; key 126; key 126; shot 09-up-to-search
key 125; osascript -e 'tell application "System Events" to keystroke "o" using command down'; sleep 4; shot 10-open; pkill TextEdit
log show --last 5m --predicate 'process == "cardinal" OR process CONTAINS "WebContent"' --style compact 2>/dev/null | grep -iE "error|fault|exception" | tail -60 > $S/applog.txt
cp ~/Library/Logs/DiagnosticReports/*ardinal* $S/ 2>/dev/null
quit
