#!/bin/bash
# macOS 27：官方 0.1.23 → 之前空白的包 → 现在发布的新版，每一步截图
set -x
S=$PWD/shots; ROOT=$PWD
shot() { screencapture -x "$S/$1.png"; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep 0.6; }
typ() { osascript -e "tell application \"System Events\" to keystroke \"$1\""; sleep 2; }
grant() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier_type,indirect_object_identifier,flags) VALUES ('kTCCServiceSystemPolicyAllFiles','com.cardinal.one',0,2,4,1,0,'UNUSED',0);"; sudo killall tccd; sleep 2; }
start() { /Applications/Cardinal.app/Contents/MacOS/cardinal > "$S/$1.log" 2>&1 & sleep $2; osascript -e 'tell application "Cardinal" to activate'; sleep 1; }
quit() { osascript -e 'quit app "Cardinal"'; sleep 5; pkill -x cardinal; sleep 1; }
mkdir -p ~/Documents/t; for i in 1 2 3 4 5; do echo $i > ~/Documents/t/zzgamelife-$i.txt; done
sw_vers; csrutil status; ls -d ~/Library/Safari ~/Library/Containers/com.apple.stocks
shot 00-desktop
curl -fsSL -o /tmp/off.dmg https://github.com/cardisoft/cardinal/releases/download/v0.1.23/Cardinal_0.1.23_aarch64.dmg
hdiutil attach -quiet -nobrowse -mountpoint /tmp/off /tmp/off.dmg; ditto /tmp/off/Cardinal.app /Applications/Cardinal.app; hdiutil detach /tmp/off
open /Applications/Cardinal.app; sleep 12; shot 01-official-first-open; quit
grant; start official 60; typ zzgamelife; shot 02-official-search; quit
curl -fsSL -o /tmp/bad.zip https://github.com/Solomenn/test/raw/019c09a35b13aa97c3e8b1c0702ce925dc6f4dae/ci/bad.zip
CARDINAL_ZIP=/tmp/bad.zip bash install.sh; sleep 12; shot 03-bad-after-install; quit
grant; start bad 25; typ zzgamelife; key 125; shot 04-bad; quit
curl -fsSL https://raw.githubusercontent.com/Solomenn/test/cardinal-build/install.sh | bash; sleep 12; shot 05-new-after-install; quit
grant; start new 25; typ zzgamelife; key 125; shot 06-new; quit
open /Applications/Cardinal.app; sleep 15; typ zzgamelife; key 125; shot 07-new-second-open
log show --last 6m --predicate 'process == "cardinal" OR process CONTAINS "WebKit" OR process CONTAINS "WebContent"' --style compact 2>/dev/null | grep -iE "error|fault|exception|crash|terminat|denied" | tail -150 > $S/applog.txt
cp ~/Library/Logs/DiagnosticReports/*ardinal* ~/Library/Logs/DiagnosticReports/*WebKit* $S/ 2>/dev/null
quit
