# 测试用：在 GitHub 的 Mac 机器上直接往系统权限数据库里写记录，
# 给 AccountyCat 和测试工具打开"辅助功能""模拟鼠标""录屏""读桌面、文稿、下载文件夹"的权限（需要 sudo）
import os
import sqlite3
import sys
import time

root = sys.argv[1]
clients = [
    "dev.accountycat.AC",
    "/Applications/AC.app/Contents/MacOS/AC",
    "/usr/bin/osascript",
    "/tmp/Mouse",
    "/bin/bash",
    "/bin/sh",
    "/usr/sbin/screencapture",
    "/usr/local/opt/runner/provisioner/provisioner",
    "/opt/hca/hosted-compute-agent",
]
services = ["kTCCServiceAccessibility", "kTCCServicePostEvent", "kTCCServiceScreenCapture", "kTCCServiceSystemPolicyDesktopFolder", "kTCCServiceSystemPolicyDocumentsFolder", "kTCCServiceSystemPolicyDownloadsFolder", "kTCCServiceSystemPolicyAllFiles"]
dbs = [
    "/Library/Application Support/com.apple.TCC/TCC.db",
    os.path.expanduser(f"~{os.environ.get('SUDO_USER', 'runner')}/Library/Application Support/com.apple.TCC/TCC.db"),
]

for db in dbs:
    if not os.path.exists(db):
        print("missing", db)
        continue
    con = sqlite3.connect(db)
    cols = [r[1] for r in con.execute("PRAGMA table_info(access)")]
    print(db, cols)
    for svc in services:
        for c in clients:
            values = {
                "service": svc, "client": c, "client_type": 1 if c.startswith("/") else 0,
                "auth_value": 2, "auth_reason": 4, "auth_version": 1, "csreq": None, "policy_id": None,
                "indirect_object_identifier_type": 0, "indirect_object_identifier": "UNUSED",
                "indirect_object_code_identity": None, "flags": 0, "last_modified": int(time.time()),
                "pid": None, "pid_version": None, "boot_uuid": "UNUSED", "last_reminded": 0,
            }
            use = [k for k in cols if k in values]
            sql = f"INSERT OR REPLACE INTO access ({','.join(use)}) VALUES ({','.join('?' * len(use))})"
            try:
                con.execute(sql, [values[k] for k in use])
            except Exception as e:
                print("fail", svc, c, e)
    # 允许 AC 问 Edge 当前标签页的标题（真机上第一次会弹窗问用户）
    vals = {"service": "kTCCServiceAppleEvents", "client": "dev.accountycat.AC", "client_type": 0, "auth_value": 2, "auth_reason": 4,
            "auth_version": 1, "indirect_object_identifier_type": 0, "indirect_object_identifier": "com.microsoft.edgemac",
            "flags": 0, "last_modified": int(time.time()), "boot_uuid": "UNUSED", "last_reminded": 0}
    use = [k for k in cols if k in vals]
    for c, t in (("dev.accountycat.AC", 0), ("/opt/hca/hosted-compute-agent", 1)):
        vals["client"], vals["client_type"] = c, t
        con.execute(f"INSERT OR REPLACE INTO access ({','.join(use)}) VALUES ({','.join('?' * len(use))})", [vals[k] for k in use])
    con.commit()
    con.close()
print("granted")
