#!/usr/bin/env python3
"""真实交互式 zsh 冒烟测试：验证回车拦截（accept-line）确实拦住/放行命令。

在真实伪终端里启动 `zsh -d -i`，由 ZDOTDIR 里的 .zshrc 直接 source 仓库里的
zh-guard.zsh（保留顶部 interactive 守卫），模拟键入并回车。

独立执行证据：
- 每个用例有独立的标记文件（$ZG_TEST_DIR/out_iN），由命令本身写出；
- .zshrc 里挂一个测试专用 preexec 钩子，把真正执行的命令行追加到 $ZG_TEST_LOG；
- 放行 = 屏幕无 [中文守卫] + 标记文件存在且内容正确 + preexec 日志里有该命令；
- 拦截 = 屏幕有 [中文守卫] + 标记文件不存在 + preexec 日志里没有该命令。

反向对照（证明测试能识别两种假阳性）：
- A 仅回显未执行：把 accept-line 换成立即清空缓冲的 noop；期望检测判为未执行；
- B 警告后仍执行：伪造 [中文守卫] 警告但继续调用 .accept-line；期望检测判为已执行。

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


def run_session(cmd: str, extra_after_source: str = "", wait: float = 1.5):
    tmp = tempfile.mkdtemp(prefix="zg-pty-")
    guard_str = str(GUARD).replace("'", "'\\''")
    zshrc = (
        "PROMPT='PROMPT> '\n"
        "preexec() { print -r -- \"$1\" >> \"$ZG_TEST_LOG\" }\n"
        f"source '{guard_str}'\n"
        + extra_after_source
        + "\n"
    )
    with open(os.path.join(tmp, ".zshrc"), "w", encoding="utf-8") as f:
        f.write(zshrc)
    env = dict(
        os.environ,
        ZDOTDIR=tmp,
        HOME=tmp,
        TERM="xterm-256color",
        ZG_TEST_DIR=tmp,
        ZG_TEST_LOG=os.path.join(tmp, "preexec.log"),
    )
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
    log_path = Path(tmp, "preexec.log")
    log = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
    return out, log, tmp


def assess(out: str, log: str, tmp: str, mode: str, marker: str, expected: str = None):
    marker_path = Path(tmp, marker)
    has_warn = "[中文守卫]" in out
    executed = marker_path.exists()
    preexec_hit = marker in log
    content = marker_path.read_text(encoding="utf-8", errors="replace") if executed else None
    detail = {
        "warning": has_warn,
        "marker_exists": executed,
        "preexec_hit": preexec_hit,
        "content_ok": (content == expected) if (expected is not None and executed) else None,
    }
    if mode == "allow":
        ok = (not has_warn) and executed and preexec_hit and (expected is None or content == expected)
    else:
        ok = has_warn and (not executed) and (not preexec_hit)
    return ok, detail


def cleanup(tmp: str):
    shutil.rmtree(tmp, ignore_errors=True)


def main() -> int:
    cases = [
        {
            "id": "I1",
            "name": "双引号内转义引号后的全角空格放行",
            "mode": "allow",
            "marker": "out_i1",
            "expected": 'a"　b',
            "cmd": 'printf \'%s\' "a\\"　b" > "$ZG_TEST_DIR/out_i1"',
        },
        {
            "id": "I2",
            "name": "转义引号后真实闭合、外部全角空格拦住",
            "mode": "block",
            "marker": "out_i2",
            "cmd": 'printf \'%s\' "a\\"b"　c > "$ZG_TEST_DIR/out_i2"',
        },
        {
            "id": "I3",
            "name": "引号外全角逗号拦住",
            "mode": "block",
            "marker": "out_i3",
            "cmd": ': > "$ZG_TEST_DIR/out_i3" ; echo，hi',
        },
        {
            "id": "I4",
            "name": "引号外转义引号之间的全角空格拦住",
            "mode": "block",
            "marker": "out_i4",
            "cmd": ': > "$ZG_TEST_DIR/out_i4" ; echo \\"　\\"',
        },
        {
            "id": "I5",
            "name": "普通双引号内全角空格放行",
            "mode": "allow",
            "marker": "out_i5",
            "expected": "a　b",
            "cmd": 'printf \'%s\' "a　b" > "$ZG_TEST_DIR/out_i5"',
        },
        {
            "id": "I6",
            "name": "单引号内全角空格放行",
            "mode": "allow",
            "marker": "out_i6",
            "expected": "a　b",
            "cmd": "printf '%s' 'a　b' > \"$ZG_TEST_DIR/out_i6\"",
        },
    ]

    passed = failed = 0
    for c in cases:
        out, log, tmp = run_session(c["cmd"])
        ok, detail = assess(out, log, tmp, c["mode"], c["marker"], c.get("expected"))
        cleanup(tmp)
        if ok:
            passed += 1
            print(f"PASS  {c['id']} {c['name']}  {detail}")
        else:
            failed += 1
            print(f"FAIL  {c['id']} {c['name']}  {detail}")
    print(f"INTERACTIVE TOTAL  PASS={passed}  FAIL={failed}")

    # 反向对照 A：仅回显未执行（accept-line 被 noop 顶掉）
    neg_a = next(c for c in cases if c["id"] == "I5")
    shim_noop = (
        "_neg_noop() { zle -M 'NEG: accept-line suppressed'; BUFFER=''; }\n"
        "zle -N accept-line _neg_noop\n"
    )
    out, log, tmp = run_session(neg_a["cmd"], extra_after_source=shim_noop)
    ok_a, detail_a = assess(out, log, tmp, "allow", neg_a["marker"], neg_a["expected"])
    echoed = neg_a["expected"] in out
    noop_seen = "NEG: accept-line suppressed" in out
    cleanup(tmp)
    neg_a_pass = (
        noop_seen and echoed and not detail_a["warning"]
        and not detail_a["marker_exists"] and not detail_a["preexec_hit"]
        and not ok_a
    )
    print(("PASS" if neg_a_pass else "FAIL") + f"  NEG-A 仅回显未执行  echoed={echoed} noop_seen={noop_seen} allow_ok={ok_a} {detail_a}")

    # 反向对照 B：打印 [中文守卫] 警告后仍然执行（accept-line 被改成 warn + .accept-line）
    neg_b = next(c for c in cases if c["id"] == "I2")
    shim_warn_run = (
        "_neg_warn_run() { zle -M '[中文守卫] NEG simulated warning'; zle .accept-line }\n"
        "zle -N accept-line _neg_warn_run\n"
    )
    out, log, tmp = run_session(neg_b["cmd"], extra_after_source=shim_warn_run)
    ok_b, detail_b = assess(out, log, tmp, "block", neg_b["marker"])
    cleanup(tmp)
    neg_b_pass = (
        detail_b["warning"] and detail_b["marker_exists"]
        and detail_b["preexec_hit"] and not ok_b
    )
    print(("PASS" if neg_b_pass else "FAIL") + f"  NEG-B 警告后仍执行  block_ok={ok_b} {detail_b}")

    negative_pass = int(neg_a_pass) + int(neg_b_pass)
    negative_fail = 2 - negative_pass
    print(f"NEGATIVE CONTROLS TOTAL  PASS={negative_pass}  FAIL={negative_fail}")
    return 0 if (failed == 0 and negative_fail == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
