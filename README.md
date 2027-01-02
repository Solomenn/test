<img src="icon.png" width="96" alt="合盖不睡图标">

# 合盖不睡（LidAwake）

点一下菜单栏图标，在"合盖不睡"和"正常睡眠"之间切换。需要 macOS 14 或更新。

## 安装和更新

打开「终端」，粘贴这一行，按回车：

```
curl -fsSL https://raw.githubusercontent.com/Solomenn/test/lid-awake/install.sh | bash
```

第一次安装要输一次开机密码，以后切换和更新都不用再输。这个密码用来写一条规则（/etc/sudoers.d/lidawake）：你的账户运行"合盖不睡"和"恢复正常睡眠"这两条命令时不用密码，别的命令照旧。

## 卸载

先切回月亮，右键点图标退出，再在「终端」里运行：

```
sudo rm -rf /etc/sudoers.d/lidawake /Applications/LidAwake.app
```

## 用法

- **太阳图标**：合盖不睡。合上盖子，程序照样运行。
- **月亮图标**：正常睡眠。合上盖子，Mac 就睡眠。
- **左键点图标**：切换。
- **右键点图标**：开机启动、退出。
- 退出程序不会改睡眠设置。退出前是太阳，退出后合盖仍然不睡。

太阳状态下不要把 Mac 合盖放进包里，它还在运行，会发热、耗电。
