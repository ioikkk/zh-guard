# Changelog

## v0.1.3

* 修复：`_guard_check` 引号状态机不处理反斜杠转义——双引号内 `\"` 提前闭合引号导致后续全角字符误报；引号外 `\"` / `\'` 被当成开引号导致全角字符漏报。
* 新增：`tests/run_guard_tests.zsh` 规则层回归（原有 4 条 + 本次 32 条转义用例，共 36 条）；`tests/interactive_smoke.py` 真实交互式 zsh 回车拦截冒烟（6 条 + 2 条反向对照，用独立标记文件和 preexec 证据判定执行）。反向对照 NEG-A 改用 I5 并校验 noop 钩子确实运行、回显含期望文本；NEG-B 校验 preexec 命中。
* 发布：`install.sh` 默认安装版本与 Homebrew formula 模板 URL 更新为 `v0.1.3`。
* 已知限制（进入 backlog，本次不扩展解析器）：嵌套命令替换 `$(...)`、ANSI-C 引号 `$'...'`、heredoc、反引号命令替换；测试中的固定等待时间也记入 backlog。详见 README / TESTING。

## v0.1.2

* 修复：`install.sh` 没有复制 `zh-guard-ai.zsh`，脚本安装的用户拿不到 `zg setup` / `zz`（AI 层静默缺失）。
* 安装后三个脚本齐全：`zh-guard.zsh`、`zh-guard.plugin.zsh`、`zh-guard-ai.zsh`。

## v0.1.1

* 新增 AI 解释层（可选），三种后端：`api` / `local`(Ollama) / `cli`(官方 CLI，吃订阅额度)。
* `zg setup` 配置后端；`zz` 解释最近一条失败命令，并记进 `~/.zh-guard/notebook.md` 学习本。
* 发出去前自动遮掉 password / token / Bearer / sk- 等秘密。
* 只在用户输入 `zz` 时调用，不自动发。
* AI 层定位升级为“终端学习助手”：`zz` 按五段解释（哪里错了、命令是什么、怎么用、为什么、安全边界）。
* 修复：请求体去掉 `temperature`，兼容只接受 1 的模型（如 Kimi）。
* 修复：`codex` 调用加 `--skip-git-repo-check --sandbox read-only`，解释任务不再拿文件写入权限。
* 已知成本：codex 单次解释约 1.8 万 tokens（其 harness 开销）；想便宜可改用 `api` 后端。

## v0.1.0

* 首个发布版本。
* 全角标点、全角空格的提示。
* 数字 1 与字母 l 混淆、大写命令的提示。
* 命令找不到时给出修改建议。
* 新增 `install.sh`：安装 / 卸载，自动写 `.zshrc`，加过不重复。
* 新增 Homebrew tap 支持（`Formula/zh-guard.rb`）。
* 修复：`accept-line` 改为链式包裹，不再顶掉其他插件的回车处理。
* 修复：全角字符出现在行首 / 行尾时的上下文越界。
* 新增 `zh-guard.plugin.zsh`，便于 oh-my-zsh / antigen / zinit 加载。
