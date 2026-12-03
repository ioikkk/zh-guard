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
| `cli` | `codex exec` 真实调用成功（需加 `--skip-git-repo-check`）；`claude` 仍 401（OAuth 过期） | `echo` 验参数 + 真实 `codex exec` | 通过（真实回复“嗨，小郭，我在。”；`zz` 成功解释 `ls9` 并写入 notebook.md；五段提示词下输出五段，与 Kimi 一致） |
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
