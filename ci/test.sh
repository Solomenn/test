#!/bin/bash
# 测试：在 GitHub 的 macOS 26 机器上摆一个和用户截图一样的桌面，先写好一套盒子设置，再模拟鼠标操作，每一步截图，结果写进 shots/result.txt
set -x
cd "$(dirname "$0")/.."
S=$PWD/shots; B=build; D=~/Desktop; DUMP=$S/dump.json
EXE=/Applications/DesktopBoxes.app/Contents/MacOS/DesktopBoxes
shot() { screencapture -x "$S/$1.png"; }
say() { echo "$*" | tee -a "$S/result.txt"; }
# box 盒子名 字段 → 这个盒子在 dump.json 里的某个字段
box() { python3 -c "
import json
for b in json.load(open('$DUMP')):
    if b['name']=='$1': print(b['$2'])"; }
# at 盒子名 文件名 → 文件中心点；@title 标题中间；@button 标题右边的切换按钮；@corner 右下角；@blank 盒子底部空白处
at() { python3 - "$DUMP" "$@" <<'P'
import json,sys
d,box,what=sys.argv[1:]
for b in json.load(open(d)):
    if b["name"]==box:
        up=b["up"]; ty=b["y"]+(b["h"]-16 if up else 16)   # 朝上展开时标题在盒子最下面
        p={"@title":(b["x"]+b["w"]/2-20,ty),"@button":(b["x"]+b["w"]-20,ty),"@corner":(b["x"]+b["w"]-8,b["y"]+(8 if up else b["h"]-8)),"@blank":(b["x"]+b["w"]/2,b["y"]+b["h"]-14)}.get(what) or b["items"][what]
        print(int(p[0]),int(p[1]))
P
}
has() { python3 -c "
import json
print('yes' if any(b['name']=='$1' and '$2' in b['order'] for b in json.load(open('$DUMP'))) else 'no')"; }
geo() { python3 -c "
import json
print(*[f\"{b['x']:.0f},{b['y']:.0f} {b['w']:.0f}x{b['h']:.0f}\" for b in json.load(open('$DUMP')) if b['name']=='$1'])"; }
# drag x1 y1 x2 y2 [停顿秒数]：按下，分 10 步移过去，停一会儿再松开
drag() { $B/Mouse down $1 $2; for i in 1 2 3 4 5 6 7 8 9 10; do $B/Mouse move $(( $1 + ($3-$1)*i/10 )) $(( $2 + ($4-$2)*i/10 )); done; sleep ${5:-0.4}; $B/Mouse up $3 $4; sleep 1.2; }
hidden() { defaults read com.apple.WindowManager StandardHideDesktopIcons 2>/dev/null || echo 0; }

# 输入文字：像键盘一样逐字输入
typetext() { $B/Mouse type "$1"; sleep 0.3; }
$B/Mouse release 0 0

# 桌面：和用户截图一样的文件和文件夹，再加一张"截图.png"
mkdir -p $D ~/Downloads
for f in testvir 手写代码练习 limestart-extension snow-evening "neelnanda-thoughtmemo (1)" "neelnanda-thoughtmemo (2)" neelnanda-thoughtmemo 附件 面试文稿 QuickRecProjects 语音转文字 pen else; do mkdir -p "$D/$f"; done
echo hello > $D/笔记.txt
for f in 代码-模型结构 ACM输入输出 手写代码汇总 QA-第三周整理 简历; do cupsfilter $D/笔记.txt > "$D/$f.pdf" 2>/dev/null; done
python3 -c "
import struct,zlib
W,H=1024,768
rows=b''.join(b'\\0'+b''.join(bytes((60+x*90//W,80+y*90//H,110+(x*y)%50)) for x in range(W)) for y in range(H))
c=lambda k,d: struct.pack('>I',len(d))+k+d+struct.pack('>I',zlib.crc32(k+d))
open('/tmp/w.png','wb').write(b'\\x89PNG\\r\\n\\x1a\\n'+c(b'IHDR',struct.pack('>IIBBBBB',W,H,8,2,0,0,0))+c(b'IDAT',zlib.compress(rows))+c(b'IEND',b''))"
osascript -e 'tell application "System Events" to set picture of every desktop to "/tmp/w.png"'
cp /tmp/w.png $D/简历.png; cp /tmp/w.png $D/简历头像.png; cp /tmp/w.png $D/截图.png
# 修改时间：ACM 最早，笔记居中，代码-模型结构最新（测按修改时间排序）
touch -t 202612010900 $D/ACM输入输出.pdf; touch -t 202612100900 $D/笔记.txt; touch -t 202612200900 $D/代码-模型结构.pdf
echo x > ~/Downloads/外面来的.txt
( cd /tmp && echo z > z.txt && zip -q $D/压缩包.zip z.txt )
sleep 2; shot 00-before

# 盒子设置（屏幕 1024×768，坐标从屏幕左下角算）
python3 - <<P
import json,os
def b(i,n,k,x,y,w,h,**o): return dict(id=i,name=n,kind=k,x=x,y=y,w=w,h=h,collapsed=False,**o)
s=dict(boxes=[b("recent","最近使用","recent",664,520,340,210), b("folder","文件夹","folder",664,100,340,400),
  b("document","文档","document",304,560,340,170), b("image","图片","image",304,330,340,210,autoCollapse=True),
  b("other","其他","other",304,40,340,240,autoCollapse=True),
  b("interview","面试","custom",20,450,264,280,rules=["简历","QA","手写代码"],color="蓝"),
  b("downloads","下载","portal",20,110,264,320,path=os.path.expanduser("~/Downloads"),view="icon",locked=True)], assign={}, inode={})
open("/tmp/saved.hex","w").write(json.dumps(s,ensure_ascii=False).encode().hex())
P
defaults write com.solomenn.desktopboxes saved -data "$(cat /tmp/saved.hex)"
defaults write com.solomenn.desktopboxes dumpPath "$DUMP"
say "reduce transparency: $(defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1)"
open /Applications/DesktopBoxes.app; sleep 7; shot 01-start
say "running: $(pgrep -x DesktopBoxes | wc -l | tr -d ' ') processes (want 2)"
say "desktop icons hidden: $(hidden) (want 1)"
say "rules -> 面试: 简历.pdf $(has 面试 简历.pdf), 简历.png $(has 面试 简历.png), QA $(has 面试 QA-第三周整理.pdf), 手写代码练习 $(has 面试 手写代码练习) (want yes yes yes yes)"
say "文档 view $(box 文档 view) (want list); 下载 view $(box 下载 view) (want icon); 下载 has 外面来的.txt: $(has 下载 外面来的.txt) (want yes)"
say "图片 folded at start: $(box 图片 folded), height $(box 图片 h) (want True 32)"

# 双击桌面空白处（"其他"盒子是空的、没显示，那里是空白）→ 全部盒子藏起来；再双击 → 回来；双击盒子里的文件 → 打开文件，盒子不藏
nboxes() { python3 -c "import json; print(len(json.load(open('$DUMP'))))"; }
N0=$(nboxes); $B/Mouse dclick 474 600; sleep 1.5; shot 01b-quick-hidden
say "double click empty desktop: boxes $N0 -> $(nboxes) (want 0)"
cat $DUMP.log 2>&1 | tee -a $S/result.txt
$B/Mouse dclick 474 600; sleep 1.5; shot 01c-quick-shown
say "double click again: boxes $(nboxes) (want $N0)"
$B/Mouse dclick $(at 面试 简历.pdf); sleep 3; shot 01d-dclick-file
$B/Mouse dclick 600 10; sleep 1.5
say "double click the empty part of the menu bar: boxes $(nboxes) (want $N0)"
say "double click a file in a box: boxes $(nboxes) (want $N0), front app $(lsappinfo info -only name $(lsappinfo front) | sed 's/.*=//')"
osascript -e 'tell application "Preview" to quit' -e 'tell application "Reminders" to quit' 2>/dev/null; sleep 1

# 鼠标移到"面试"盒子上 → 切换按钮和右下角斜线淡入（截图看样子）
$B/Mouse hover $(at 面试 @blank); sleep 1; shot 01e-hover-look
$B/Mouse hover 520 740; sleep 1

# 标题右边的按钮：列表 → 图标 → 列表
$B/Mouse click $(at 文档 @button); sleep 1.2; shot 02-icon-view
say "文档 after button: $(box 文档 view) (want icon)"
$B/Mouse click $(at 文档 @button); sleep 1.2
say "文档 after button again: $(box 文档 view) (want list)"

# 右键菜单 → 排序 → 修改时间，全用鼠标点：
#   菜单第一项"显示方式"在点击处往下 11 点，每项高 24 点，所以"排序"在往下 35 点；鼠标停在"排序"上，子菜单在右边打开，"修改时间"是子菜单第二项
say "文档 order by name: $(box 文档 order)"
read X Y < <(at 文档 @title)
$B/Mouse rclick $X $Y; sleep 1; $B/Mouse hover $((X+30)) $((Y+35)); sleep 1; shot 03-sort-menu
read MX MY < <(python3 -c "print($X+250, $Y+59)")
$B/Mouse hover $((X+150)) $((Y+35)); sleep 0.3; $B/Mouse hover $MX $MY; sleep 0.5; shot 03b-sort-submenu; $B/Mouse click $MX $MY; sleep 1.5
say "文档 order by date: $(box 文档 order) (want 代码-模型结构.pdf, 笔记.txt, ACM输入输出.pdf)"

# 自动收起：鼠标移到"图片"标题上 → 展开；移开 → 收起
$B/Mouse hover $(at 图片 @title); sleep 1.2; shot 04-hover-open
say "图片 hovered: folded $(box 图片 folded), height $(box 图片 h) (want False 210)"
$B/Mouse hover 520 740; sleep 1.8; shot 04b-hover-away
say "图片 after mouse left: folded $(box 图片 folded) (want True)"

# 右键菜单 → 展开方式 → 第 n 项（1 一直展开，2 鼠标移上去时展开，3 点击标题展开）：
#   "展开方式"是菜单第四项，在点击处往下 11 + 24×3 点；鼠标停在上面，子菜单在右边打开，第 n 项和它同高再往下 24×(n−1) 点
#   子菜单在右边放不下时（盒子靠屏幕右边），macOS 把它开在左边
foldmode() { read X Y < <(at $1 @title); $B/Mouse rclick $X $Y; sleep 1; $B/Mouse hover $((X+30)) $((Y+83)); sleep 0.8
  if [ $((X+340)) -gt 1024 ]; then MID=$((X-10)); SX=$((X-80)); else MID=$((X+150)); SX=$((X+250)); fi
  $B/Mouse hover $MID $((Y+83)); sleep 0.3; $B/Mouse hover $SX $((Y+83+24*($2-1))); sleep 0.4; shot "fold-menu-$1-$2"; $B/Mouse click $SX $((Y+83+24*($2-1))); sleep 1.2; }

# 从右键菜单把"文件夹"盒子换成"鼠标移上去时展开"
foldmode 文件夹 2
say "文件夹 right after turning on 自动收起 (mouse still on it): folded $(box 文件夹 folded) (want False)"
$B/Mouse hover 520 740; sleep 1.8; shot 04c-menu-auto-away
say "文件夹 after mouse left: folded $(box 文件夹 folded) (want True)"
$B/Mouse hover $(at 文件夹 @title); sleep 1.2
say "文件夹 hovered again: folded $(box 文件夹 folded) (want False)"
$B/Mouse hover 520 740; sleep 1.8
say "文件夹 after mouse left again: folded $(box 文件夹 folded) (want True)"
foldmode 文件夹 1; $B/Mouse hover 520 740; sleep 1.8
say "文件夹 after 一直展开: folded $(box 文件夹 folded) (want False)"

# 点击标题展开：换成这种方式 → 马上收起；单击标题 → 展开；再单击 → 收起；拖动标题 → 只挪位置，不切换
foldmode 文档 3; $B/Mouse hover 520 740; sleep 1
say "文档 click mode: folded $(box 文档 folded) (want True)"
$B/Mouse click $(at 文档 @title); sleep 1; shot 04d-click-open
say "文档 clicked: folded $(box 文档 folded) (want False)"
$B/Mouse click $(at 文档 @title); sleep 1
say "文档 clicked again: folded $(box 文档 folded) (want True)"
# 展开以后点别处 → 收回去：点桌面空白处、点别的盒子里的文件；点自己里面的文件 → 不收
$B/Mouse click $(at 文档 @title); sleep 1; $B/Mouse click 474 600; sleep 1.5
say "文档 open, click empty desktop: folded $(box 文档 folded) (want True)"
$B/Mouse click $(at 文档 @title); sleep 1.2; $B/Mouse click $(at 文档 笔记.txt); sleep 1
say "文档 open, click its own file: folded $(box 文档 folded) (want False)"
$B/Mouse click $(at 面试 简历.pdf); sleep 1.5
say "文档 open, click a file in 面试: folded $(box 文档 folded) (want True)"
G1=$(geo 文档); read X Y < <(at 文档 @title); drag $X $Y $((X+40)) $Y; G2=$(geo 文档)
say "文档 dragged title: folded $(box 文档 folded), $G1 -> $G2 (want True, moved right 40)"
read X Y < <(at 文档 @title); drag $X $Y $((X-40)) $Y
$B/Mouse dclick $(at 文档 @title); sleep 1
say "文档 double clicked title: folded $(box 文档 folded) (want False 双击 = 单击两次的第一下展开，第二下不算)"
foldmode 文档 1; $B/Mouse hover 520 740; sleep 1
say "文档 back to 一直展开: folded $(box 文档 folded) (want False)"

# 拖文件到收起的"图片"标题上 → 展开 → 放进去
read X Y < <(at 文档 代码-模型结构.pdf); read TX TY < <(at 图片 @title)
$B/Mouse down $X $Y; for i in 1 2 3 4 5 6 7 8 9 10; do $B/Mouse move $(( X + (TX-X)*i/10 )) $(( Y + (TY-Y)*i/10 )); done
sleep 1.5; shot 05-drag-over-title
for i in 1 2 3 4 5; do $B/Mouse move $TX $(( TY + 20*i )); done; sleep 0.6; $B/Mouse up $TX $(( TY + 100 )); sleep 1.5; shot 05b-dropped
say "drag onto folded 图片: in 图片 $(has 图片 代码-模型结构.pdf), still on desktop $([ -f $D/代码-模型结构.pdf ] && echo yes) (want yes yes)"
$B/Mouse hover 520 740; sleep 1.8

# 锁定：拖"下载"的标题，位置不变
G1=$(geo 下载); read X Y < <(at 下载 @title); drag $X $Y $((X+80)) $((Y+40)); G2=$(geo 下载)
say "locked 下载: $G1 -> $G2 (want same)"

# 文件夹盒子：把"笔记.txt"从"文档"拖进"下载" → 文件移进 ~/Downloads
drag $(at 文档 笔记.txt) $(at 下载 @blank); shot 06-into-portal
say "into 下载: in ~/Downloads $([ -f ~/Downloads/笔记.txt ] && echo yes), left desktop $([ -e $D/笔记.txt ] || echo yes), shown in 下载 $(has 下载 笔记.txt) (want yes yes yes)"

# 改大小：拖"文档"的右下角
P1=$(geo 文档); read X Y < <(at 文档 @corner); drag $X $Y $((X+40)) $((Y+40)); P2=$(geo 文档)
say "resize 文档: $P1 -> $P2 (want 宽和高各多 40；高吸成和最近使用一样的 210)"

# ⌃⌥B：盒子放到所有窗口前面，再按一次放回去
osascript -e 'tell application "Finder"
open (path to documents folder)
set bounds of front Finder window to {200, 120, 900, 680}
end tell'; sleep 2; shot 07-finder-over-boxes
$B/Mouse chord 11 0 0; sleep 1.5; shot 07b-peek
say "after ⌃⌥B: level $(box 文档 level) (want 3)"
$B/Mouse chord 11 0 0; sleep 1.5; shot 07c-unpeek
say "after ⌃⌥B again: level $(box 文档 level) (want 3 以下)"
osascript -e 'tell application "Finder" to close every window'; sleep 1

# 改名：选中"pen"，回车，输入 pen2，回车 → 文件夹改名；再右键"其他"以外的盒子标题 → 新建盒子 → 输入"项目"
$B/Mouse click $(at 文件夹 pen); sleep 0.8; $B/Mouse key 36 0 0; sleep 0.8; typetext pen2; shot 10-renaming; $B/Mouse key 36 0 0; sleep 1.5
say "rename pen -> pen2: $([ -d $D/pen2 ] && echo yes) (want yes)"
read X Y < <(at 文件夹 @title); $B/Mouse rclick $X $Y; sleep 1
$B/Mouse click $((X+40)) $((Y+11+24*4+35)); sleep 1.5; typetext 项目; shot 11-new-box; $B/Mouse key 36 0 0; sleep 1.5
say "new box 项目: $(geo 项目) (want a position)"
drag $(at 文件夹 limestart-extension) $(at 项目 @blank); shot 12-into-new-box
say "limestart-extension in 项目: $(has 项目 limestart-extension), still on desktop $([ -d $D/limestart-extension ] && echo yes) (want yes yes)"

# ===== 几段完整的用户操作 =====
# 1. "其他"放在屏幕底部附近、开着自动收起：鼠标移上去 → 朝上展开，标题不动，整个盒子在屏幕可用区域里；移开后回到原位
G0=$(geo 其他); T0=$(at 其他 @title); $B/Mouse hover $(at 其他 @title); sleep 1.2; shot 13-bottom-box-open
say "bottom auto box: folded $(box 其他 folded), in screen $(box 其他 inScreen), $G0 -> $(geo 其他), title $T0 -> $(at 其他 @title) (want False True, title same)"
$B/Mouse hover 520 740; sleep 1.8
say "bottom auto box after mouse left: $(geo 其他) (want $G0)"

# 2. 隐藏全部盒子 → 这时桌面上多了一个文件 → 再双击显示：盒子都回来，新文件在"文档"里
N=$(nboxes); $B/Mouse dclick 474 600; sleep 1.5
echo hi > $D/新文件.md; sleep 2
say "hidden, new file arrived: boxes $(nboxes) (want 0)"
$B/Mouse dclick 474 600; sleep 1.5; shot 14-shown-with-new-file
say "shown again: boxes $(nboxes) (want $N), 文档 has 新文件.md $(has 文档 新文件.md) (want yes)"

# 3. 隐藏全部盒子 → 按 ⌃⌥B：盒子回来并且放到最前面；再按一次放回桌面
$B/Mouse dclick 474 600; sleep 1.5
$B/Mouse chord 11 0 0; sleep 1.5; shot 15-peek-after-hide
say "hidden then ⌃⌥B: boxes $(nboxes) level $(box 文档 level) (want $N 3)"
$B/Mouse chord 11 0 0; sleep 1.5

# 3b. 有个后台小工具在屏幕上铺了一层看不见的透明窗口：双击桌面空白处照样能隐藏；
#     再用一次不带"第二下"标记的双击（两下相隔 0.15 秒）显示回来
$B/Overlay & OVL=$!; sleep 2
$B/Mouse dclick 474 600; sleep 1.5
say "with a full-screen overlay: double click hides: boxes $(nboxes) (want 0)"
$B/Mouse dclick2 474 600; sleep 1.5
say "double click without click count shows: boxes $(nboxes) (want $N)"
kill $OVL; sleep 1

# 4. 改文件名改到一半，单击桌面空白处 → 和访达一样，算改完
$B/Mouse click $(at 文件夹 else); sleep 0.8; $B/Mouse key 36 0 0; sleep 0.8; typetext else2; sleep 0.3
$B/Mouse click 474 600; sleep 1.5; shot 16-rename-click-away
say "rename then click away: else2 $([ -d $D/else2 ] && echo yes) (want yes)"

# 5. 把文件从盒子拖进访达窗口（"文稿"文件夹）→ 文件离开桌面，盒子里也没有了
osascript -e 'tell application "Finder"
open (path to documents folder)
set bounds of front Finder window to {330, 300, 1000, 700}
end tell'; sleep 2
drag $(at 文档 新文件.md) 760 520 0.8; shot 17-drag-to-finder
say "drag to Finder: in ~/Documents $([ -f ~/Documents/新文件.md ] && echo yes), left desktop $([ -e $D/新文件.md ] || echo yes), gone from 文档 $( [ "$(has 文档 新文件.md)" = no ] && echo yes) (want yes yes yes)"
osascript -e 'tell application "Finder" to close every window'; sleep 1

# 6. 辅助线：按住"文档"的标题先往右挪 12 点（超过 8 点才算拖动），再挪回到右 4 点、下 3 点，停住截图（应该吸回原位，画出黄色辅助线），再松开
G1=$(geo 文档); read X Y < <(at 文档 @title)
$B/Mouse down $X $Y; for i in 4 8 12 8 4; do $B/Mouse move $((X+i)) $((Y+3)); done; sleep 0.8; shot 18-guides; $B/Mouse up $((X+4)) $((Y+3)); sleep 1
say "nudge 文档 by 4,3: $G1 -> $(geo 文档) (want same 吸回原位)"
# 拖着"文档"往右挪 60 点（附近没有可以对齐的东西）→ 不吸，挪 60
read X Y < <(at 文档 @title); drag $X $Y $((X+60)) $Y; say "move 文档 right 60: $(geo 文档) (want x 加 60)"
read X Y < <(at 文档 @title); drag $X $Y $((X-58)) $Y; say "move back 58: $(geo 文档) (want $G1 吸回)"

# ===== 动画：放慢 8 倍，每隔 0.3 秒截一张 =====
frames() { for i in $(seq 1 $2); do shot "anim-$1-$i"; sleep 0.3; done; }
defaults write com.solomenn.desktopboxes slowAnimations -float 8; sleep 1
$B/Mouse hover $(at 图片 @title); frames 1-expand 6; sleep 1
$B/Mouse hover 520 740; sleep 0.6; frames 2-collapse 6; sleep 1
$B/Mouse dclick 474 600; frames 3-hide 6; sleep 1
$B/Mouse dclick 474 600; frames 4-show 6; sleep 1
$B/Mouse click $(at 文档 @button); frames 5-view 4; sleep 1
$B/Mouse hover $(at 其他 @title); frames 6-expand-up 6; sleep 1
$B/Mouse hover 520 740; sleep 0.6; frames 7-collapse-up 6; sleep 1
defaults delete com.solomenn.desktopboxes slowAnimations; sleep 1

# 程序被强制结束 → 桌面图标回来；再打开 → 设置都在
kill -9 $(ps -axo pid,args | grep "$EXE" | grep -v guard | grep -v grep | awk '{print $1}'); sleep 6
say "after crash: desktop icons hidden $(hidden) (want 0)"
open /Applications/DesktopBoxes.app; sleep 7; shot 08-reopened
say "reopened: hidden $(hidden), 面试 color $(box 面试 color), 文档 order $(box 文档 order) (want 1, 蓝, by date)"
osascript -e 'quit app id "com.solomenn.desktopboxes"'; sleep 4
say "after quit: hidden $(hidden), click wallpaper $(defaults read com.apple.WindowManager EnableStandardClickToShowDesktop 2>&1 | tail -1), processes $(pgrep -x DesktopBoxes | wc -l | tr -d ' ') (want 0 1 0)"
shot 09-after-quit
cp ~/Library/Logs/DiagnosticReports/DesktopBoxes* $S/ 2>/dev/null
log show --last 6m --predicate 'process == "DesktopBoxes"' --style compact 2>/dev/null | grep -iE "error|fault|exception" | head -60 > $S/app-log.txt
