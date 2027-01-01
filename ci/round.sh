#!/bin/bash
# 在 GitHub 的测试 Mac 上跑一轮：恢复成没测过的样子 → 编译 → 装进「应用程序」→ 打开权限 → 模拟操作并截图 → 结果推到 desktop-boxes-shots 分支
# 用法：bash ci/round.sh 这次测试的提交号
SHA=$1
cd "$(dirname "$0")/.."
# 上一轮留下的东西收走：退出程序，桌面图标恢复显示，设置清掉，上一轮的桌面文件和截图移到 /tmp/old-时间 里（不删除）
osascript -e 'quit app id "com.solomenn.desktopboxes"' 2>/dev/null
sleep 2
pkill -x DesktopBoxes; pkill -x Snow
# 上一轮可能误开的程序都关掉，免得窗口挡在桌面上
for a in TextEdit Preview Reminders "System Settings" Calendar Notes Safari Mail Maps Photos Music; do pkill -x "$a"; done
osascript -e 'tell application "Finder" to close every window' 2>/dev/null
defaults write com.apple.WindowManager StandardHideDesktopIcons -bool false
defaults delete com.apple.WindowManager EnableStandardClickToShowDesktop 2>/dev/null
# 重启管桌面的 WindowManager：上一轮点过壁纸时，它会一直停在"显示桌面项目"的状态，键盘输入会被它抢走
# 这台测试 Mac 默认开着"降低透明度"，磨砂玻璃会被画成实心色；关掉它，截图才是用户 Mac 上的样子
defaults write com.apple.universalaccess reduceTransparency -bool false
killall WindowManager 2>/dev/null
sleep 4
defaults delete com.solomenn.desktopboxes 2>/dev/null
OLD=/tmp/old-$(date +%s)
mkdir -p "$OLD/Desktop"
find ~/Desktop -mindepth 1 -maxdepth 1 -exec mv {} "$OLD/Desktop/" \;
for d in Downloads Documents; do mkdir -p "$OLD/$d"; find ~/$d -mindepth 1 -maxdepth 1 -exec mv {} "$OLD/$d/" \; ; done
# 重启访达：关掉上一轮可能留下的提示框（例如"要不要替换同名文件"）
killall Finder; sleep 3
[ -e /tmp/snow ] && mv /tmp/snow "$OLD/"
[ -e shots ] && mv shots "$OLD/"
mkdir -p shots
sw_vers > shots/machine.txt
if bash ci/build.sh > shots/build.txt 2>&1; then
  ( cd build && ditto -c -k --keepParent DesktopBoxes.app DesktopBoxes.zip )
  DBX_ZIP=$PWD/build/DesktopBoxes.zip DBX_NOOPEN=1 bash install.sh > shots/install.txt 2>&1
  sudo python3 ci/grant.py "$PWD" > shots/grant.txt 2>&1
  # 有 ci/only 这个文件 → 只跑它里面写的那个测试，不发布新版本；没有 → 先跑 ci/jump.sh，再跑全部测试，然后发布
  # 一轮测试最多 8 分钟，超时就停下，照样把已有的截图推上去
  if [ -f ci/only ]; then
    perl -e 'alarm 240; exec @ARGV' bash "$(cat ci/only)" > shots/test-trace.txt 2>&1
  else
  perl -e 'alarm 240; exec @ARGV' bash ci/jump.sh > shots/jump-trace.txt 2>&1
  perl -e 'alarm 480; exec @ARGV' bash ci/test.sh > shots/test-trace.txt 2>&1
  gh release view desktop-boxes >/dev/null 2>&1 \
    && gh release upload desktop-boxes build/DesktopBoxes.zip --clobber \
    || gh release create desktop-boxes build/DesktopBoxes.zip --target desktop-boxes --latest=false --title "桌面盒子" --notes "用 README 里的一行命令安装。"
  fi
else
  echo "编译失败" > shots/result.txt
fi
echo "$SHA" > shots/sha.txt
( cd shots && git init -q -b desktop-boxes-shots && git add -A \
  && git -c user.name="github-actions[bot]" -c user.email="github-actions[bot]@users.noreply.github.com" commit -qm "shots $SHA" \
  && git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}" desktop-boxes-shots )
