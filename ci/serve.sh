#!/bin/bash
# 在 GitHub 的 Mac 机器上一直开着（最多 5 个半小时）：
#   每 5 秒看一次 desktop-boxes 分支有没有新提交
#   有新提交 → 换成新代码，跑一轮 ci/round.sh（编译、测试、截图推到 desktop-boxes-shots、新版本传到 Releases）
#   没有 → 接着等
# 先把自己拷到 /tmp 再运行：换新代码时这个文件会被改，bash 边读边执行，原地被改会出错
if [ "$0" != /tmp/serve.sh ]; then cp "$0" /tmp/serve.sh; cd "$(dirname "$0")/.."; exec bash /tmp/serve.sh; fi
END=$(( $(date +%s) + 330 * 60 ))
LAST=""
while [ "$(date +%s)" -lt "$END" ]; do
  # 写全 refs/heads/：仓库里还有一个同名的发布标签 desktop-boxes，只写名字时 git 会先拿标签
  if git fetch -q origin +refs/heads/desktop-boxes:refs/remotes/origin/desktop-boxes 2>/dev/null; then
    NEW=$(git rev-parse refs/remotes/origin/desktop-boxes)
    if [ "$NEW" != "$LAST" ]; then
      git reset -q --hard "$NEW"
      echo "== $(date '+%H:%M:%S') 测试 $NEW"
      bash ci/round.sh "$NEW"
      LAST=$NEW
    fi
  fi
  sleep 5
done
