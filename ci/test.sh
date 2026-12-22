#!/bin/bash
# 测试：在 GitHub 的 macOS 26 机器上摆一个和用户截图一样的桌面，模拟鼠标键盘操作，每一步截图，结果写进 shots/result.txt
set -x
cd "$(dirname "$0")/.."
S=$PWD/shots; B=build; D=~/Desktop; DUMP=$S/dump.json
EXE=/Applications/DesktopBoxes.app/Contents/MacOS/DesktopBoxes
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a "$S/result.txt"; }
# at 盒子名 文件名 → 文件中心点；at 盒子名 @title → 标题中心；@corner → 右下角；@blank → 盒子底部空白处
at() { python3 - "$DUMP" "$@" <<'P'
import json,sys
d,box,what=sys.argv[1:]
for b in json.load(open(d)):
    if b["name"]==box:
        p={"@title":(b["x"]+b["w"]/2,b["y"]+16),"@corner":(b["x"]+b["w"]-8,b["y"]+b["h"]-8),"@blank":(b["x"]+b["w"]/2,b["y"]+b["h"]-14)}.get(what) or b["items"][what]
        print(int(p[0]),int(p[1]))
P
}
has() { python3 - "$DUMP" "$@" <<'P'
import json,sys
d,box,name=sys.argv[1:]
print("yes" if any(b["name"]==box and name in b["items"] for b in json.load(open(d))) else "no")
P
}
geo() { python3 -c "
import json,sys
print(*[f\"{b['x']:.0f},{b['y']:.0f} {b['w']:.0f}x{b['h']:.0f}\" for b in json.load(open('$DUMP')) if b['name']=='$1'])"; }
drag() { # x1 y1 x2 y2
  $B/Mouse down $1 $2; for i in 1 2 3 4 5 6 7 8 9 10; do $B/Mouse move $(( $1 + ($3-$1)*i/10 )) $(( $2 + ($4-$2)*i/10 )); done; sleep 0.4; $B/Mouse up $3 $4; sleep 1.2; }
# 输入文字：放进剪贴板再按 ⌘V 粘贴（逐字发 Unicode 按键在这台测试 Mac 上跑过几轮后会失灵）
typetext() { printf %s "$1" | pbcopy; sleep 0.3; $B/Mouse cmd 9 0 0; sleep 0.3; }
hidden() { defaults read com.apple.WindowManager StandardHideDesktopIcons 2>/dev/null || echo 0; }

mkdir -p $D ~/Downloads
for f in testvir 手写代码练习 limestart-extension snow-evening "neelnanda-thoughtmemo (1)" "neelnanda-thoughtmemo (2)" neelnanda-thoughtmemo 附件 面试文稿 QuickRecProjects 语音转文字 pen else; do mkdir -p "$D/$f"; done
echo hello > $D/笔记.txt
for f in 代码-模型结构 ACM输入输出 手写代码汇总 QA-第三周整理 简历; do cupsfilter $D/笔记.txt > "$D/$f.pdf" 2>/dev/null; done
python3 -c "
import struct,zlib
W,H=1024,768
rows=b''.join(b'\0'+b''.join(bytes((60+x*90//W,80+y*90//H,110+(x*y)%50)) for x in range(W)) for y in range(H))
c=lambda k,d: struct.pack('>I',len(d))+k+d+struct.pack('>I',zlib.crc32(k+d))
open('/tmp/w.png','wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',W,H,8,2,0,0,0))+c(b'IDAT',zlib.compress(rows))+c(b'IEND',b''))"
osascript -e 'tell application "System Events" to set picture of every desktop to "/tmp/w.png"'
screencapture -x $D/简历.png; cp $D/简历.png $D/简历头像.png
echo x > ~/Downloads/外面来的.txt
sleep 2; shot 00-before
FILES=$(ls $D | wc -l | tr -d ' ')

defaults write com.solomenn.desktopboxes dumpPath "$DUMP"
defaults write com.solomenn.desktopboxes logKeys -bool true
open /Applications/DesktopBoxes.app; sleep 6; shot 01-start
say "running: $(pgrep -x DesktopBoxes | wc -l | tr -d ' ') processes (want 2: 主程序 + 守着它的小进程)"
say "desktop icons hidden: $(hidden) (want 1)"
say "folder box has pen: $(has 文件夹 pen), 文档 has 简历.pdf: $(has 文档 简历.pdf), 图片 has 简历.png: $(has 图片 简历.png) (want yes yes yes)"

cp $D/简历.png $D/新截图.png; sleep 2
say "new file shows up: $(has 图片 新截图.png) (want yes)"

say "input source: $(defaults read ~/Library/Preferences/com.apple.HIToolbox AppleSelectedInputSources 2>&1 | tr -s ' \n' ' ')"
say "front app before: $(lsappinfo info -only name $(lsappinfo front) 2>&1)"
# 改大小：拖"图片"盒子的右下角，往右 40、往下 40（这一步不靠键盘）
P1=$(geo 图片); read X Y < <(at 图片 @corner); drag $X $Y $((X+40)) $((Y+40)); P2=$(geo 图片); shot 01b-resize
say "resize 图片 by corner: $P1 -> $P2 (want 宽和高各多 40)"
$B/Mouse rclick $(at 文档 @title); sleep 1; shot 02-box-menu
$B/Mouse key 125 0 0; $B/Mouse key 36 0 0; sleep 1.5
say "front app while renaming box: $(lsappinfo info -only name $(lsappinfo front) 2>&1)"
typetext 面试; sleep 0.5; shot 03-new-box; $B/Mouse key 36 0 0; sleep 1
say "new box: $(geo 面试) (want a position)"

drag $(at 文档 简历.pdf) $(at 面试 @blank)
drag $(at 文件夹 面试文稿) $(at 面试 @blank); shot 04-dragged
say "dragged: $(has 面试 简历.pdf) $(has 面试 面试文稿) (want yes yes); path unchanged: $([ -f $D/简历.pdf ] && echo yes) (want yes)"

$B/Mouse click $(at 文件夹 pen); sleep 1
$B/Mouse key 36 0 0; sleep 0.8; shot 05-renaming
say "front app while renaming file: $(lsappinfo info -only name $(lsappinfo front) 2>&1)"; typetext pen2; $B/Mouse key 36 0 0; sleep 1.5
say "rename folder: $([ -d $D/pen2 ] && echo yes) $([ -d $D/pen ] && echo still-old) (want yes)"
mv $D/简历.pdf $D/简历-新版.pdf; sleep 2
log show --last 3m --predicate 'process == "DesktopBoxes" AND eventMessage CONTAINS "DesktopBoxes key"' --style compact > $S/keys.txt 2>&1
say "keys seen by app: $(grep -c 'DesktopBoxes key' $S/keys.txt)"
say "renamed outside, still in 面试: $(has 面试 简历-新版.pdf) (want yes)"

$B/Mouse click $(at 图片 简历.png); sleep 0.5; $B/Mouse key 49 0 0; sleep 3; shot 06-quicklook; $B/Mouse key 49 0 0; sleep 1.5

$B/Mouse rclick $(at 图片 新截图.png); sleep 1; shot 07-file-menu; $B/Mouse key 53 0 0; sleep 0.5
$B/Mouse click $(at 图片 新截图.png); sleep 0.5; $B/Mouse cmd 51 0 0; sleep 2
say "trash: gone from desktop $([ -e $D/新截图.png ] || echo yes), gone from box $(has 图片 新截图.png) (want yes no)"

G1=$(geo 面试); read X Y < <(at 面试 @title); drag $X $Y $((X+60)) $((Y-90)); G2=$(geo 面试)
read X Y < <(at 面试 @corner); drag $X $Y $((X+20)) $((Y+60)); G3=$(geo 面试)
$B/Mouse dclick $(at 面试 @title); sleep 1.5; G4=$(geo 面试); shot 08-collapsed
$B/Mouse dclick $(at 面试 @title); sleep 1.5; G5=$(geo 面试)
say "move: $G1 -> $G2; resize -> $G3; collapse -> $G4 (want height 32); expand -> $G5 (want same as resize)"

mdutil -s / | tee -a $S/result.txt
$B/Mouse dclick $(at 文档 笔记.txt); sleep 12; shot 09-opened
say "double click opened TextEdit: $(pgrep -x TextEdit >/dev/null && echo yes) (want yes); in 最近使用 after 12 s: $(has 最近使用 笔记.txt); lastused: $(mdls -name kMDItemLastUsedDate $D/笔记.txt)"
osascript -e 'tell application "Finder" to activate'; sleep 25
say "in 最近使用 after 37 s: $(has 最近使用 笔记.txt) (want yes); lastused: $(mdls -name kMDItemLastUsedDate $D/笔记.txt)"
pkill TextEdit; sleep 1

osascript -e 'tell application "Finder"
open (path to downloads folder)
set w to front Finder window
set current view of w to icon view
set bounds of w to {20, 420, 330, 700}
end tell' ; sleep 2; shot 10-finder
osascript -e 'tell application "Finder" to set position of item "外面来的.txt" of (path to downloads folder) to {150, 90}'; sleep 1.5; shot 11-finder
drag 355 562 $(at 文件夹 @blank); shot 11b-from-finder
say "dragged from Finder: on desktop $([ -f $D/外面来的.txt ] && echo yes), left Downloads $([ -e ~/Downloads/外面来的.txt ] || echo yes), in box $(has 文件夹 外面来的.txt) (want yes yes yes)"

U=$(ps -o time= -p $(pgrep -x DesktopBoxes | head -1)); sleep 20; say "cpu time: $U -> $(ps -o time= -p $(pgrep -x DesktopBoxes | head -1)) after 20 s idle; memory $(ps -o rss= -p $(pgrep -x DesktopBoxes | head -1)) KB"

osascript -e 'tell application "Finder" to close every window'; sleep 1
say "click wallpaper setting while running: $(defaults read com.apple.WindowManager EnableStandardClickToShowDesktop 2>&1 | tail -1) (want 0)"
$B/Mouse click 130 120; sleep 3; shot 11c-click-wallpaper
$B/Mouse click 130 120; sleep 3; shot 11d-click-wallpaper-again
# 和用户的雪花程序一起运行：雪在盒子后面，双击空白处以后盒子还在、还能点
( cd /tmp && git clone -q --depth 1 https://github.com/Solomenn/snow-background snow && bash snow/app/build.sh ) ; SNOW=$(find /tmp/snow -name Snow.app -maxdepth 4 | head -1); echo "$SNOW"
open "$SNOW"; sleep 8; shot 15-snow
$B/Mouse dclick 130 200; sleep 2.5; shot 16-snow-cover
$B/Mouse click $(at 文件夹 testvir); sleep 1; shot 17-snow-click
$B/Mouse dclick 130 200; sleep 2; pkill -x Snow; sleep 1
kill -9 $(ps -axo pid,args | grep "$EXE" | grep -v guard | grep -v grep | awk '{print $1}'); sleep 6
say "after crash: desktop icons hidden $(hidden) (want 0)"; shot 12-after-crash
open /Applications/DesktopBoxes.app; sleep 9
say "reopened: hidden $(hidden), box 面试 $(geo 面试) (want 1 and $G5), still has $(has 面试 简历-新版.pdf)"; shot 13-reopened
osascript -e 'quit app id "com.solomenn.desktopboxes"'; sleep 3
say "click wallpaper setting after quit: $(defaults read com.apple.WindowManager EnableStandardClickToShowDesktop 2>&1 | tail -1) (want 1)"
say "after quit: hidden $(hidden), processes $(pgrep -x DesktopBoxes | wc -l | tr -d ' ') (want 0 0 之后小进程也退出)"
sleep 3; say "guard left: $(pgrep -x DesktopBoxes | wc -l | tr -d ' ') (want 0)"
shot 14-after-quit
say "files: $FILES at start, $(ls $D | wc -l | tr -d ' ') now (want 多 1 个：从访达拖来的)"
cp ~/Library/Logs/DiagnosticReports/DesktopBoxes* $S/ 2>/dev/null
log show --last 6m --predicate 'process == "DesktopBoxes"' --style compact 2>/dev/null | grep -iE "error|fault|exception" | head -60 > $S/app-log.txt
