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
# 用用户要粘贴的那一行命令装一遍线上的包
rm -rf /Applications/Cardinal.app
curl -fsSL https://raw.githubusercontent.com/Solomenn/test/cardinal-build/install.sh | bash; sleep 8; shot 90-installed; quit
codesign --verify --deep --strict /Applications/Cardinal.app && echo 签名没问题
unzip -p "$ROOT/build/Cardinal.zip" Cardinal.app/Contents/MacOS/cardinal | cmp - /Applications/Cardinal.app/Contents/MacOS/cardinal && echo 和测过的一样
