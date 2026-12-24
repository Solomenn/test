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
system_profiler SPDisplaysDataType | head -40; sysctl kern.hv_vmm_present
swift -e 'import Metal; print("Metal", MTLCreateSystemDefaultDevice()?.name ?? "none")'
/Applications/Safari.app/Contents/MacOS/Safari /tmp/a.html >/dev/null 2>&1 & sleep 10
ps aux | grep -i "webkit" | grep -v grep | awk '{print $11}'; pkill Safari
ls -t ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports | head -30
F=$(ls -t ~/Library/Logs/DiagnosticReports/*GPU* /Library/Logs/DiagnosticReports/*GPU* 2>/dev/null | head -1); [ -n "$F" ] && head -c 6000 "$F"
log show --last 2m --style compact 2>/dev/null | grep -iE "WebKit.GPU|GPUProcess" | cut -c1-400 | head -60
quit; grant; start new 25; typ zzgamelife; key 125
osascript -e 'tell application "System Events" to tell process "cardinal" to get value of every static text of UI element 1 of scroll area 1 of group 1 of group 1 of window 1' 2>&1 | head -c 1500; echo
osascript -e 'tell application "System Events" to tell process "cardinal" to get entire contents of window 1' 2>&1 | tr ',' '\n' | head -40
quit
