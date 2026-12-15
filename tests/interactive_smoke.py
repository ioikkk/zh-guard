#!/usr/bin/env python3
"""真实交互式 zsh 冒烟测试：验证回车拦截（accept-line）仍在工作。

在真实伪终端里启动 `zsh -d -i`，由 ZDOTDIR 里的 .zshrc source 仓库里的
zh-guard.zsh（保留文件顶部的 interactive 守卫），模拟用户输入并回车，
检查：该拦的停住并显示 [中文守卫]，该放的正常执行。

用法：python3 tests/interactive_smoke.py
依赖：带 pty 的环境（真实终端/本机）；受限沙箱里 openpty 会被拒绝。
"""
import os
import pty
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUARD = ROOT / "zh-guard.zsh"


def clean(b: bytes) -> str:
    s = b.decode("utf-8", "replace")
    s = re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]", "", s)
    s = re.sub(r"\x1b\][^\x07]*\x07", "", s)
    return s.replace("\r", "\n")


def run_case(cmd: str, wait: float = 1.5):
    tmp = tempfile.mkdtemp(prefix="zg-pty-")
    with open(os.path.join(tmp, ".zshrc"), "w", encoding="utf-8") as f:
        f.write("PROMPT='PROMPT> '\n")
        f.write(f"source '{GUARD}'\n")
    env = dict(os.environ, ZDOTDIR=tmp, HOME=tmp, TERM="xterm-256color")
    master, slave = pty.openpty()
    p = subprocess.Popen(
        ["zsh", "-d", "-i"],
        stdin=slave, stdout=slave, stderr=slave,
        env=env, cwd=tmp, preexec_fn=os.setsid, close_fds=True,
    )
    os.close(slave)
    buf = b""
    end = time.time() + 1.0
    while time.time() < end:
        r, _, _ = select.select([master], [], [], 0.1)
        if r:
            try:
                buf += os.read(master, 65536)
            except OSError:
                break
    os.write(master, (cmd + "\r").encode("utf-8"))
    end = time.time() + wait
    while time.time() < end:
        r, _, _ = select.select([master], [], [], 0.1)
        if r:
            try:
                data = os.read(master, 65536)
            except OSError:
                break
            if not data:
                break
            buf += data
    out = clean(buf)
    p.terminate()
    try:
        p.wait(timeout=1)
    except subprocess.TimeoutExpired:
        p.kill()
    os.close(master)
    shutil.rmtree(tmp, ignore_errors=True)
    return out


def main() -> int:
    cases = [
        ("I1 双引号内转义引号后的全角空格放行", 'echo "a\\"　b"', "allow", 'a"　b'),
        ("I2 转义引号后真实闭合、外部全角空格拦住", 'echo "a\\"b"　c', "block", None),
        ("I3 引号外全角逗号拦住", "echo，hi", "block", None),
        ("I4 引号外转义引号之间的全角空格拦住", 'echo \\"　\\"', "block", None),
        ("I5 普通双引号内全角空格放行", 'echo "a　b"', "allow", "a　b"),
        ("I6 单引号内全角空格放行", "echo 'a　b'", "allow", "a　b"),
    ]
    passed = failed = 0
    for name, cmd, mode, expected in cases:
        out = run_case(cmd)
        blocked = "[中文守卫]" in out
        if mode == "block":
            ok = blocked
        else:
            ok = (not blocked) and (expected in out)
        if ok:
            passed += 1
            print(f"PASS  {name}")
        else:
            failed += 1
            print(f"FAIL  {name}  cmd={cmd!r}  blocked={blocked}")
            print("      screen tail:", repr(out[-300:]))
    print(f"INTERACTIVE TOTAL  PASS={passed}  FAIL={failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
