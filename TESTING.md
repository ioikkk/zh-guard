# zh-guard 测试记录

本文件记录 v0.1.1 的验证过程。规则层与 AI 层分开记，能自动验的自动验，不能的写明原因。

## 环境

- macOS，zsh
- `claude` 已安装（登录过期）；`codex` 已安装（沙箱内无法初始化）；未安装 `ollama`
- `jq`、`curl` 可用

## 一、规则层（`_guard_check`）

用非交互 zsh 加载去掉 zle 部分的脚本，直接调用检查函数：

| 输入 | 期望 | 结果 |
|---|---|---|
| `ls（x`（全角括号） | 命中，报第 3 个字 | 通过 |
| `CD` | 提示写成小写 `cd` | 通过 |
| `ls 报告（最终）.pdf` | 误拦（已知限制） | 通过（符合预期） |
| `echo ok` | 放行 | 通过（rc=0） |

## 二、回车拦截（`accept-line`）

- 改法：先用 `zle -A accept-line _zh_guard_accept_line_orig` 存下原 widget，再 `zle -N accept-line _guard_accept_line` 插队。
- 自动验证：**做不到**。沙箱里 `script` 申请伪终端被拒（`openpty: Operation not permitted`），无法模拟回车。
- 手动验证：**通过**（2026-12-03，真实终端）。输入 `ls（x`（全角括号）被拦下，底部提示“第 3 个字是中文的「（」…把上面的中文符号换成英文的再回车，或按 Ctrl+C 取消”；输入 `ls` 正常执行，不受影响。

## 三、AI 层（三种后端）

真实服务受阻，改用本地 mock 端点验证请求构造与响应解析；`cli` 用 `echo` 验证参数传递。

| 后端 | 真实服务状态 | 验证方式 | 结果 |
|---|---|---|---|
| `cli` | `codex exec` 真实调用成功（需加 `--skip-git-repo-check`）；`claude` 仍 401（OAuth 过期） | `echo` 验参数 + 真实 `codex exec` | 通过（真实回复中文问候；`zz` 成功解释 `ls9` 并写入 notebook.md；五段提示词下输出五段，与 Kimi 一致） |
| `api` | Kimi Code（`https://api.kimi.com/coding/v1`，模型 `kimi-for-coding`） | 本地 mock + 真实 Kimi 调用 | 通过（mock 返回 `MOCK_API_OK`；真实调用按五段解释 `ls9`） |
| `local` | Qwen2.5-0.5B-Instruct（GGUF q4_k_m，自 ModelScope 下载后 `ollama create qwen05`） | 真实调用 `zz` → `/api/generate` | **通路通过**（五段完整、学习本写入）；**质量不足**（0.5B 解释错误） |

mock 服务：`python3 mock_ai.py`，监听 `127.0.0.1:8790`，同时响应 `/v1/chat/completions` 与 `/api/generate`。

## 四、待补测

1. `claude` 重新登录后，验证 `ZG_CLI_CMD="claude -p"` 的真实请求。
2. `local` 质量验证：0.5B 只验证了通路；正式质量需用 `qwen2.5:1.5b` 以上重跑（当前网络 1GB 约需 1.5 小时）。

## 五、问题修复记录

- Kimi 只接受 `temperature: 1`，原请求写死 `0.2` 导致 400；已从请求体移除该字段。
- 提示词从“不要输出多余内容”改为五段式教学，避免把举例砍掉；改后 Kimi 实测五段齐全。

## 六、local 后端真实推理回执（2026-12-04）

- **模型**：Qwen2.5-0.5B-Instruct，GGUF q4_k_m（491MB），自 ModelScope 下载后 `ollama create qwen05` 注册。
- **为什么是 0.5B**：Ollama 官方 registry 被代理解析到假 IP（`198.18.x.x`）；HF / 魔搭 / hf-mirror 均限速 150–190KB/s，1GB 需约 1.5 小时，故先用 468MB 的 0.5B 验证通路。
- **调用链**：zh-guard 的 `zz` → `_guard_ai_ask`（local 分支）→ `127.0.0.1:11434/api/generate`，非单独测 Ollama。
- **结果**：五段结构完整、学习本写入成功；但 0.5B 把「`ls` 后面多打了一个 `9`」解释成「`9` 不是目录编号」，第 3 段例子自相矛盾，**内容质量不合格**。
- **结论**：local 通路已验证；正式使用建议 `qwen2.5:1.5b` 或以上。

## 结论

规则层、回车拦截、cli（codex）与 api（Kimi）均已真实验证；local 通路已真实验证，但 0.5B 质量不足，未达可用标准。

## 七、v0.1.2 分发修复验收（2026-12-04）

- **缺陷**：v0.1.1 的 `install.sh` 未复制 `zh-guard-ai.zsh`，脚本安装后 AI 层静默缺失（`zh-guard.zsh` 只在文件存在时才加载它）。
- **候选包安装**（排除 `.git` 打包，隔离 HOME）：三个脚本齐全——`zh-guard.zsh`、`zh-guard.plugin.zsh`、`zh-guard-ai.zsh`。
- **交互式 zsh**（`zsh -i`，`INTERACTIVE=yes`）：`zg`、`zz` 均为函数；`zg setup` 成功写入配置；`zz` 真实调用并写入学习本。
- **真实解释质量**：Kimi api 五段正常；local（Qwen2.5-0.5B）仍不合格（把 `ls9` 说成"缺少一个点"）。
- **升级**：v0.1.1 安装后仅 2 个脚本；用 v0.1.2 覆盖后三个脚本齐全，原 `notebook.md` 保留，`.zshrc` 仍只有 1 条 source。
- **重复安装**：`.zshrc` 仍 1 条。
- **卸载**：仅保留 `notebook.md`，source 行清零，原 `.zshrc` 不变。
- **限制**：隔离 HOME 中 codex cli 不可用（凭据在 `~/.codex`，隔离后 401），故真实解释用 Kimi api 验收。


## 八、v0.1.3 引号与转义修复验证（2026-12-15）

> 基线 commit：`46713eb`。以下记录为候选分支阶段的测试结果；正式发布提交上的回归结果见「正式发布回归」。
> 环境：macOS，zsh 5.9（arm64-apple-darwin25.0）。

### 缺陷与根因

- `_guard_check` 的引号状态机不处理反斜杠转义。
- 双引号内 `\"` 被当成闭合引号：后面的全角字符被误拦（误报）；真实闭合之后引号外的全角字符被吃掉（漏报）。
- 引号外的 `\"` / `\'` 被当成开引号：引号外的全角字符漏报。
- 单引号内反斜杠在 zsh 里不是转义，原版在单引号上的行为碰巧正确；修复保持这一点。

### 修复

- `_guard_check` 的逐字符循环增加 `esc` 状态：引号外和双引号内，`\` 使下一个字符不参与引号开合；单引号内不做转义处理。
- 引号外、被反斜杠转义的全角字符仍然提示（只纠正引号边界，不改变「引号外全角字符要拦」的规则）。
- 未改 AI 层、`command_not_found_handler` 与 zle 绑定。

### 规则层回归（非交互）

命令：

```sh
zsh tests/run_guard_tests.zsh
```

- 共 36 条：原有 4 条（全角括号、大写命令、文件名含全角括号的已知限制、正常命令）+ 本轮 32 条转义回归（单双引号、转义引号、1–6 个连续反斜杠、混合、中文标点）。
- 修复后：**PASS=36 FAIL=0**。
- 同一套用例对原版 `zh-guard.zsh`：**PASS=25 FAIL=11**（验证这些用例确实能抓出旧缺陷）。
- 说明：`zh-guard.zsh` 首行有 interactive 守卫，非交互测试只在临时副本里移除了那一行；产品文件未改。

### 真实交互式 zsh 回车拦截（保留 interactive 守卫）

命令：

```sh
python3 tests/interactive_smoke.py
```

做法：真实伪终端里启动 `zsh -d -i`，ZDOTDIR 的 `.zshrc` 直接 source 仓库里的 `zh-guard.zsh`（含首行 `[[ -o interactive ]] || return 0`），模拟输入并回车。

执行证据（独立交叉审查指出旧版「检查期望字符串是否出现在屏幕输出」会把终端回显当成执行成功，且只凭 `[中文守卫]` 不能证明未执行；已按以下方式重写测试，产品逻辑未改）：

- 每个用例的独立标记文件：由命令本身写入 `$ZG_TEST_DIR/out_iN`；
- 测试专用 `preexec` 钩子：把真正执行的命令行追加到 `$ZG_TEST_LOG`；
- 放行 = 屏幕无 `[中文守卫]` + 标记文件存在且内容正确 + preexec 日志含该命令；
- 拦截 = 屏幕有 `[中文守卫]` + 标记文件不存在 + preexec 日志不含该命令。

结果：**INTERACTIVE TOTAL PASS=6 FAIL=0**；另加 **2 条反向对照 PASS=2 FAIL=0**。

| 用例 | 输入（命令写入标记文件） | 判定依据 | 结果 |
|---|---|---|---|
| I1 | `printf '%s' "a\"　b" > "$ZG_TEST_DIR/out_i1"` | 放行：无警告、标记存在且内容为 `a"　b`、preexec 命中 | PASS |
| I2 | `printf '%s' "a\"b"　c > "$ZG_TEST_DIR/out_i2"` | 拦截：有 `[中文守卫]`、标记不存在、preexec 未命中 | PASS |
| I3 | `: > "$ZG_TEST_DIR/out_i3" ; echo，hi` | 拦截：有 `[中文守卫]`、标记不存在、preexec 未命中 | PASS |
| I4 | `: > "$ZG_TEST_DIR/out_i4" ; echo \"　\"` | 拦截：有 `[中文守卫]`、标记不存在、preexec 未命中 | PASS |
| I5 | `printf '%s' "a　b" > "$ZG_TEST_DIR/out_i5"` | 放行：无警告、标记存在且内容为 `a　b`、preexec 命中 | PASS |
| I6 | `printf '%s' 'a　b' > "$ZG_TEST_DIR/out_i6"` | 放行：无警告、标记存在且内容为 `a　b`、preexec 命中 | PASS |

反向对照（证明测试能识别两类假阳性，不依赖真实守卫的缺陷）：

- **NEG-A 仅回显未执行**：用 I5 复现旧版的回显假阳性（命令文本里就含期望文本 `a　b`）。临时把 `accept-line` 换成 noop：打印 `NEG: accept-line suppressed` 并清空缓冲。要求同时确认：noop 消息出现（模拟钩子确实运行）、终端回显含 `a　b`、无 `[中文守卫]` 警告、标记文件不存在、preexec 未命中，且正式放行判定（`assess(..., "allow")`）失败。任意一项不满足，NEG-A 即为 FAIL。
- **NEG-B 警告后仍执行**：用 I2，临时把 `accept-line` 改成打印伪造 `[中文守卫]` 警告后继续调用 `.accept-line`。要求同时确认：警告出现、标记文件存在、preexec 命中，且正式拦截判定（`assess(..., "block")`）失败。任意一项不满足，NEG-B 即为 FAIL。

对照自检（临时副本，不改仓库）：向 NEG-A 注入虚假 preexec 日志（使 `preexec_hit=True`），并清空 NEG-B 的执行日志（使 `preexec_hit=False`）后重跑，两条反向对照都必须 FAIL，测试进程退出码非零（实测 NEGATIVE CONTROLS TOTAL PASS=0 FAIL=2，退出码 1）。这说明两条对照的判定确实依赖执行证据，而不是只要开关被替换就通过。

这项验证的是真实 `accept-line` 钩子，不只是调用 `_guard_check`；本轮只改测试代码，`zh-guard.zsh` 产品逻辑未动。

### 已知限制 / backlog（本轮不扩展解析器）

- 嵌套命令替换 `$(...)`：`echo "$(echo "　")"` 仍误报；`echo "$(echo 　)"` 仍漏报（外层引号把内层吞掉）。
- ANSI-C 引号 `$'...'`：`echo $'a\'　b'` 仍误报（转义单引号被当成闭合）。
- heredoc：`cat <<EOF` 的正文会被按命令检查，正文里的全角空格会误报（按行检查，不识别 heredoc）。
- 反引号命令替换：未单独实测；静态推断与嵌套命令替换同类，进入 backlog。
- 测试固定等待时间（`run_session` 启动后等 1.0s、回车后等 1.5s）：固定等待时间可能导致测试误判。如果警告先出现，而命令在观察窗口结束后才执行，测试可能提前判定拦截成功。后续考虑改为事件驱动或轮询式等待。

前四条涉及 shell 词法分析，本轮不扩展解析器，后续单独立项；固定等待时间同样进入 backlog。

### 正式发布回归（2026-12-15）

- 发布提交将 `install.sh` 的 `TAG` 更新为 `v0.1.3`；规则层、AI 层与交互测试逻辑未改。
- `zsh tests/run_guard_tests.zsh` → **TOTAL PASS=36 FAIL=0**。
- `python3 tests/interactive_smoke.py` → **INTERACTIVE TOTAL PASS=6 FAIL=0**、**NEGATIVE CONTROLS TOTAL PASS=2 FAIL=0**。

### 候选阶段边界（历史记录）

- 候选阶段只推送到分支 `v0.1.3-candidate`，未合并回 `main`、未打 tag、未发布。
- 候选阶段 `install.sh` 的 `TAG` 仍为 `v0.1.2`；正式发布提交已切换为 `v0.1.3`。
