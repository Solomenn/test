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
# 查文件总数为什么变多：看挂了哪些卷、模拟器目录里有多少文件
mount | grep -v "^map" ; date
du -sh /Library/Developer/CoreSimulator/Volumes/* 2>/dev/null
for d in /Library/Developer/CoreSimulator /Users /System /Applications /opt /usr; do echo "$d $(find $d -xdev 2>/dev/null | wc -l)"; done
echo "模拟器目录连同挂载的卷 $(find /Library/Developer/CoreSimulator 2>/dev/null | wc -l)"
