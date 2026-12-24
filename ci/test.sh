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
# 对照：拼音输入法在「文本编辑」、Cardinal 搜索框、Cardinal 选中文件后，三处各打一遍 ni + 空格
quit; grant; zh run 45
osascript -e 'tell application "TextEdit" to activate' -e 'tell application "TextEdit" to make new document'; sleep 2
/tmp/ime com.apple.inputmethod.SCIM.ITABC; sleep 1
ps aux | grep -i "SCIM" | grep -v grep | awk '{print $11}'
osascript -e 'tell application "Finder" to activate'; sleep 1; osascript -e 'tell application "TextEdit" to activate'; sleep 2
nih() { fast 'key code 45'; sleep 0.4; fast 'key code 34'; sleep 1.5; shot "$1-a"; fast 'key code 49'; sleep 1.5; shot "$1-b"; }
nih 80-textedit
osascript -e 'tell application "Cardinal" to activate'; sleep 2; fast 'keystroke "f" using command down'; sleep 0.5; key 51; sleep 1; nih 81-searchbox
/tmp/ime com.apple.keylayout.ABC; sleep 1; fast 'keystroke "f" using command down'; sleep 0.5; typ qqga; key 125; key 125
/tmp/ime com.apple.inputmethod.SCIM.ITABC; sleep 1; osascript -e 'tell application "Finder" to activate'; sleep 1; osascript -e 'tell application "Cardinal" to activate'; sleep 1.5; nih 82-selected
/tmp/ime com.apple.keylayout.ABC; osascript -e 'tell application "TextEdit" to quit saving no'; quit
