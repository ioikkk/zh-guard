# zh-guard · 中文守卫
# 在你按下回车之前，先帮你看一眼：有没有混进中文标点、有没有打错命令。
# 用法：source /path/to/zh-guard.zsh

# 非交互式 shell 里没有 zle，直接跳过
[[ -o interactive ]] || return 0 2>/dev/null

# ① 对照表：左边是中文符号，右边是电脑真正想要的英文符号
typeset -gA _guard_map=(
  '！' '!'  '，' ','  '。' '.'  '：' ':'  '；' ';'  '？' '?'
  '（' '('  '）' ')'  '【' '['  '】' ']'  '“' '"'  '”' '"'
  '‘' "'"   '’' "'"   '　' ' '  '～' '~'  '｜' '|'  '＆' '&'
)

# 这个名字电脑认不认得：外部命令、zsh 自带命令、别名、函数都算
_guard_known() { (( ${+commands[$1]} || ${+builtins[$1]} || ${+aliases[$1]} || ${+functions[$1]} )) }

# ② 检查：一个字一个字往后看，查到中文符号就记下来
_guard_check() {
  local line=$1 i ch q='' before after esc=0
  _guard_msg=''
  for (( i = 1; i <= ${#line}; i++ )); do
    ch=${line[i]}
    # 转义：引号外和双引号内，反斜杠吃掉下一个字符的语法作用；单引号内没有转义
    if (( esc )); then
      esc=0
      [[ -n $q ]] && continue
    elif [[ -n $q ]]; then
      if [[ $q == '"' && $ch == '\' ]]; then esc=1; continue; fi
      if [[ $ch == $q ]]; then q=''; fi
      continue
    elif [[ $ch == '\' ]]; then
      esc=1; continue
    elif [[ $ch == '"' || $ch == "'" ]]; then
      q=$ch; continue
    fi
    if (( ${+_guard_map[$ch]} )); then
      before=''; after=''
      (( i > 2 )) && before=${line[i-2,i-1]}
      (( i + 1 <= ${#line} )) && after=${line[i+1,i+2]}
      if [[ $ch == '　' ]]; then
        _guard_msg+="[中文守卫] …${before}【$ch】${after}… 第 $i 个字是一个全角空格（中文输入法打出来的），要换成英文输入法下的空格"$'\n'
      else
        _guard_msg+="[中文守卫] …${before}【$ch】${after}… 第 $i 个字是中文的「$ch」，电脑只认英文的「${_guard_map[$ch]}」"$'\n'
      fi
    fi
  done
  # 大写命令：Mac 的硬盘不分大小写，打 CD 会跑去执行 /usr/bin/cd，不报错但没换目录
  local -a words=( ${(z)line} ); local w=${words[1]}
  if [[ -n $w && $w != ${(L)w} ]] && (( ${+builtins[${(L)w}]} )) && ! _guard_known $w; then
    if (( ${+commands[${(L)w}]} )); then
      local what='也不会真的起作用'; [[ ${(L)w} == cd ]] && what='并不会切换目录'
      _guard_msg+="[中文守卫] 「$w」要写成小写的「${(L)w}」。有些 Mac 上大写的 $w 可能不会报错，但$what~"$'\n'
    else
      _guard_msg+="[中文守卫] 「$w」要写成小写的「${(L)w}」，命令一般全是小写~"$'\n'
    fi
  fi
  [[ -z $_guard_msg ]]
}

# ③ 拦回车：先把原来的 accept-line 存下来，只插队，不顶掉别人的
if ! zle -l 2>/dev/null | grep -qx _zh_guard_accept_line_orig; then
  zle -A accept-line _zh_guard_accept_line_orig 2>/dev/null || true
fi
_guard_accept_line() {
  if _guard_check "$BUFFER"; then
    if zle -l 2>/dev/null | grep -qx _zh_guard_accept_line_orig; then
      zle _zh_guard_accept_line_orig
    else
      zle .accept-line
    fi
  else
    zle -M "${_guard_msg}   ↑ 把上面的中文符号换成英文的再回车，或按 Ctrl+C 取消"
  fi
}
zle -N accept-line _guard_accept_line

# ④ 电脑说“不认识这个命令”的时候，帮你猜一猜
command_not_found_handler() {
  local cmd=$1 p rest why=''
  print -u2 "[中文守卫] 电脑不认识「$cmd」这个命令。"
  local guess=${${(L)cmd}//1/l}
  local bare=${guess//[[:punct:]]/}
  [[ $cmd == *[A-Z]* ]] && why+="命令一般全是小写；"
  [[ $cmd == *1* ]] && why+="数字 1 和小写字母 l 长得很像；"
  if [[ $guess != $cmd ]] && _guard_known $guess; then
    print -u2 "   是不是想打「$guess」？${why%;}~"
  elif [[ $bare != $cmd && -n $bare ]] && _guard_known $bare; then
    print -u2 "   是不是想打「$bare」？命令里多了「${cmd//[^[:punct:]]/}」这样的符号${why:+；${why%;}}~"
  fi
  for p in cd ls cat; do
    rest=${cmd#$p}
    if [[ $cmd == ${p}?* && -e ${rest/#\~/$HOME} ]]; then
      print -u2 "   是不是想打「$p $rest」？命令和后面的东西之间要空一格~"
    fi
  done
  # 记下这条失败的命令，供 zz 让 AI 解释
  if [[ -n ${_guard_ai_dir:-} ]]; then
    mkdir -p "$_guard_ai_dir" 2>/dev/null
    print -r -- "$cmd" > "$_guard_ai_dir/last" 2>/dev/null
    print -u2 "   （输入 zz 让 AI 解释这条）"
  fi
  return 127
}

# ⑤ 可选的 AI 解释层
[[ -f "${0:A:h}/zh-guard-ai.zsh" ]] && source "${0:A:h}/zh-guard-ai.zsh"
