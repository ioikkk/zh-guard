#!/bin/sh
set -eu

REPO="https://github.com/ioikkk/zh-guard"
TAG="v0.1.2"
DEST="${ZH_GUARD_DIR:-$HOME/.zh-guard}"
RC="${ZDOTDIR:-$HOME}/.zshrc"

say() { printf '%s\n' "$*"; }

uninstall() {
  if [ -f "$RC" ]; then
    tmp=$(mktemp)
    grep -vF "$DEST/zh-guard.zsh" "$RC" | grep -vF "# zh-guard" > "$tmp" || true
    cat "$tmp" > "$RC"
    rm -f "$tmp"
  fi
  if [ -d "$DEST" ]; then
    rm -f "$DEST/zh-guard.zsh" "$DEST/zh-guard.plugin.zsh" "$DEST/zh-guard-ai.zsh"
    if [ -f "$DEST/notebook.md" ]; then say "学习记录保留：$DEST/notebook.md"; fi
    if [ -f "$DEST/config.zsh" ]; then say "AI 配置保留：$DEST/config.zsh"; fi
    rmdir "$DEST" 2>/dev/null || true
  fi
  say "已卸载 zh-guard。重开终端生效。"
}

case "${1:-}" in
  --uninstall) uninstall; exit 0 ;;
esac

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -f "$here/zh-guard.zsh" ]; then
  src="$here"
else
  say "本地没有文件，尝试下载 $TAG ..."
  tmp=$(mktemp -d)
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$REPO/archive/refs/tags/$TAG.tar.gz" | tar -xz -C "$tmp" || { say "下载失败。"; exit 1; }
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- "$REPO/archive/refs/tags/$TAG.tar.gz" | tar -xz -C "$tmp" || { say "下载失败。"; exit 1; }
  else
    say "需要 curl 或 wget 才能远程安装。"; exit 1
  fi
  src=$(ls -d "$tmp"/zh-guard-* 2>/dev/null | head -1)
fi

mkdir -p "$DEST"
cp "$src/zh-guard.zsh" "$DEST/zh-guard.zsh"
[ -f "$src/zh-guard.plugin.zsh" ] && cp "$src/zh-guard.plugin.zsh" "$DEST/zh-guard.plugin.zsh" || true
[ -f "$src/zh-guard-ai.zsh" ] && cp "$src/zh-guard-ai.zsh" "$DEST/zh-guard-ai.zsh" || true

if [ -f "$RC" ] && grep -Fq "$DEST/zh-guard.zsh" "$RC"; then
  say "~/.zshrc 里已经有 source 行，跳过。"
else
  printf '\n# zh-guard\nsource "%s/zh-guard.zsh"\n' "$DEST" >> "$RC"
  say "已把 source 行写进 ${RC}。"
fi
say "装好了。重开终端，或执行：source \"$DEST/zh-guard.zsh\""
