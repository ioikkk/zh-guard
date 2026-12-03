# zh-guard-ai · AI 解释层（可选）
# 三种后端：api / local / cli。默认只在你输入 zz 时调用，不会自动花钱。

_guard_ai_dir="${ZH_GUARD_DIR:-$HOME/.zh-guard}"
_guard_ai_config="$_guard_ai_dir/config.zsh"

_guard_ai_load() {
  [[ -f "$_guard_ai_config" ]] && source "$_guard_ai_config"
}

_guard_ai_json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\t'/\\t}
  print -rn -- "$s"
}

# 发出去之前，遮掉常见秘密
_guard_ai_redact() {
  sed -E \
    -e 's/([Pp]assword|[Tt]oken|[Ss]ecret|[Aa]pi[_-]?[Kk]ey)=([^[:space:]]+)/\1=***/g' \
    -e 's/(Bearer )[A-Za-z0-9._-]+/\1***/g' \
    -e 's/(sk-[A-Za-z0-9]{8})[A-Za-z0-9._-]+/\1***/g' \
    -e 's/([A-Fa-f0-9]{32})[A-Fa-f0-9]+/\1***/g'
}

_guard_ai_prompt() {
  local cmd=$1
  cat <<EOF
你是一个终端学习助手。用户刚输入了这条命令，系统报错说命令不存在：

$cmd

请用中文，按下面五段解释，每段一两句，别写长文：
1. 哪里错了：指出最可能打错的地方。
2. 这个命令本来是什么：一句话说清它做的事。
3. 怎么用：给一两个常见写法，并说明区别。
4. 为什么这么用：让他下次能自己判断该选哪个。
5. 安全边界：说明这只是解释，不会自动执行。

不要执行任何命令；不要输出与这五段无关的内容。
EOF
}

_guard_ai_ask() {
  local prompt=$1
  case "${ZG_PROVIDER:-}" in
    api)
      command -v jq >/dev/null || { print -u2 "[zh-guard] api 模式需要 jq（brew install jq）。"; return 1; }
      local body
      body=$(printf '{"model":"%s","messages":[{"role":"user","content":"%s"}]}' \
        "$ZG_MODEL" "$(_guard_ai_json_escape "$prompt")")
      curl -fsS "${ZG_API_BASE%/}/chat/completions" \
        -H "Authorization: Bearer $ZG_API_KEY" \
        -H "Content-Type: application/json" \
        -d "$body" | jq -r '.choices[0].message.content'
      ;;
    local)
      command -v jq >/dev/null || { print -u2 "[zh-guard] local 模式需要 jq（brew install jq）。"; return 1; }
      local body
      body=$(printf '{"model":"%s","prompt":"%s","stream":false}' \
        "$ZG_LOCAL_MODEL" "$(_guard_ai_json_escape "$prompt")")
      curl -fsS "${ZG_LOCAL_URL%/}/api/generate" -d "$body" | jq -r '.response'
      ;;
    cli)
      [[ -n ${ZG_CLI_CMD:-} ]] || { print -u2 "[zh-guard] cli 模式没配置命令。"; return 1; }
      local -a cmd=( ${(z)ZG_CLI_CMD} )
      "${cmd[@]}" "$prompt"
      ;;
    *)
      print -u2 "[zh-guard] 还没配置 AI 后端。先运行：zg setup"
      return 1
      ;;
  esac
}

# 解释最近一条失败的命令
zz() {
  _guard_ai_load
  [[ -n ${ZG_PROVIDER:-} ]] || { print -u2 "[zh-guard] 还没配置。先运行：zg setup"; return 1; }
  local last="$_guard_ai_dir/last"
  [[ -f "$last" ]] || { print -u2 "[zh-guard] 最近没有失败的命令。"; return 1; }
  local cmd; cmd=$(cat "$last")
  local clean; clean=$(print -r -- "$cmd" | _guard_ai_redact)
  local prompt; prompt=$(_guard_ai_prompt "$clean")
  print -u2 "[zh-guard] 正在问 AI……"
  local answer; answer=$(_guard_ai_ask "$prompt") || { print -u2 "[zh-guard] 请求失败。"; return 1; }
  print -r -- "$answer"
  mkdir -p "$_guard_ai_dir"
  printf '\n## %s\n- 命令：`%s`\n- 解释：%s\n\n' "$(date '+%Y-%m-%d %H:%M')" "$cmd" "$answer" >> "$_guard_ai_dir/notebook.md"
  print -r -- "（已记进学习本：$_guard_ai_dir/notebook.md）"
}

# 配置
zg() {
  case "${1:-}" in
    setup) _guard_ai_setup ;;
    *) print "用法：zg setup"; return 1 ;;
  esac
}

_guard_ai_setup() {
  mkdir -p "$_guard_ai_dir"
  print "选一个 AI 后端："
  print "  1) api    自己的 API key（OpenAI 兼容）"
  print "  2) local  本地 Ollama"
  print "  3) cli    官方 CLI（claude / codex / gemini，吃订阅额度）"
  read "choice?1/2/3: "
  case "$choice" in
    1)
      read "base?Base URL（如 https://api.deepseek.com/v1）: "
      read "key?API Key: "
      read "model?模型名（如 deepseek-chat）: "
      {
        print "ZG_PROVIDER=api"
        printf 'ZG_API_BASE=%q\n' "$base"
        printf 'ZG_API_KEY=%q\n' "$key"
        printf 'ZG_MODEL=%q\n' "$model"
      } > "$_guard_ai_config"
      chmod 600 "$_guard_ai_config"
      print "配置写好了：$_guard_ai_config"
      ;;
    2)
      read "url?Ollama 地址（默认 http://localhost:11434）: "
      read "model?模型名（如 qwen2.5:7b）: "
      {
        print "ZG_PROVIDER=local"
        printf 'ZG_LOCAL_URL=%q\n' "${url:-http://localhost:11434}"
        printf 'ZG_LOCAL_MODEL=%q\n' "${model:-qwen2.5:7b}"
      } > "$_guard_ai_config"
      chmod 600 "$_guard_ai_config"
      print "配置写好了：$_guard_ai_config"
      ;;
    3)
      print "例：claude -p / codex exec --skip-git-repo-check --sandbox read-only / gemini -p"
      read "cmdline?CLI 命令: "
      {
        print "ZG_PROVIDER=cli"
        printf 'ZG_CLI_CMD=%q\n' "$cmdline"
      } > "$_guard_ai_config"
      chmod 600 "$_guard_ai_config"
      print "配置写好了：$_guard_ai_config"
      ;;
    *) print "没选。"; return 1 ;;
  esac
  print "写一条错命令试试，然后输入 zz。"
}
