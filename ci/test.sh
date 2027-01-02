#!/bin/bash
# 检查操作逻辑：只记录看到的结果，不判对错
set -x
cd "$(dirname "$0")/.."
S=shots; B=build
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a $S/result.txt; }
state() { pmset -g | awk '/SleepDisabled/{v=$2} END{print v+0}'; }
LID_ZIP=$S/LidAwake.zip bash install.sh > $S/install-out.txt 2>&1; sleep 4; shot 01-first-open
P=$(pgrep -x LidAwake); read X Y < <($B/IconPos $P)
$B/Mouse hover $X $Y; sleep 3; shot 02-hover-moon
$B/Mouse click 27 15; sleep 2; shot 03-apple-menu-moon; $B/Mouse key 53 0 0; sleep 1
$B/CtrlClick $X $Y; sleep 3; shot 04-ctrl-click; say "按住 Control 点左键后 SleepDisabled = $(state)"
$B/Mouse key 53 0 0; sleep 1
[ "$(state)" = 0 ] && { $B/Mouse click $X $Y; sleep 3; }
say "切到太阳后 SleepDisabled = $(state)"
$B/Mouse hover $X $Y; sleep 3; shot 05-hover-sun
$B/Mouse click 27 15; sleep 2; shot 06-apple-menu-sun; $B/Mouse key 53 0 0; sleep 1
open /Applications/LidAwake.app; sleep 3; shot 07-open-again
$B/Mouse rclick $X $Y; sleep 2; $B/Mouse click $((X+20)) 46; sleep 3; shot 08-login-clicked
$B/Mouse rclick $X $Y; sleep 2; shot 09-login-menu; $B/Mouse key 53 0 0; sleep 1
say "登录项：$(sfltool dumpbtm 2>/dev/null | grep -ic lidawake) 处"
say "系统显示的名字：$(mdls -name kMDItemDisplayName /Applications/LidAwake.app)"
open -R /Applications/LidAwake.app; sleep 4; shot 10-finder
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' & sleep 5; shot 11-dark
$B/Mouse rclick $X $Y; sleep 2; $B/Mouse click $((X+20)) 71; sleep 3; shot 12-quit
say "点退出后：进程 $(pgrep -x LidAwake || echo 没了)，SleepDisabled = $(state)"
rm -rf /Applications/LidAwake.app; say "把 app 删掉后：SleepDisabled = $(state)，规则文件 $(ls /etc/sudoers.d/lidawake)"
sudo -n /usr/bin/pmset -a disablesleep 0
