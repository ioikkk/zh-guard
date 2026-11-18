# zh-guard · 中文守卫
# 在你按下回车之前,先帮你看一眼:有没有混进中文标点、有没有打错命令。
# 用法:在终端里打 source ~/Documents/zh-guard/zh-guard.zsh

# ① 对照表:左边是中文符号,右边是电脑真正想要的英文符号
typeset -gA _guard_map=(
  '！' '!'  '，' ','  '。' '.'  '：' ':'  '；' ';'  '？' '?'
  '（' '('  '）' ')'  '【' '['  '】' ']'  '“' '"'  '”' '"'
  '‘' "'"   '’' "'"   '　' ' '  '～' '~'  '｜' '|'  '＆' '&'
)

# ② 检查:一个字一个字往后看,查到中文符号就记下来
_guard_check() {
  local line=$1 i ch q=''
  _guard_msg=''
  for (( i = 1; i <= ${#line}; i++ )); do
    ch=${line[i]}
    # 引号里面的字是你要写进文字里的(比如 git commit -m "第一版："),不拦
    if [[ -z $q && ( $ch == '"' || $ch == "'" ) ]]; then q=$ch; continue; fi
    if [[ -n $q && $ch == $q ]]; then q=''; continue; fi
    [[ -n $q ]] && continue
    if (( ${+_guard_map[$ch]} )); then
      # 把它前后各两个字一起带出来,一眼就能在你那行里找到它
      _guard_msg+="[中文守卫] …${line[i-2,i-1]}【$ch】${line[i+1,i+2]}… 第 $i 个字是中文的「$ch」,电脑只认英文的「${_guard_map[$ch]}」"$'\n'
    fi
  done
  [[ -z $_guard_msg ]]   # 没找到问题 = 放行
}

# ③ 拦回车:有问题就不执行,把话说给你听,命令留在原地让你改
_guard_accept_line() {
  if _guard_check "$BUFFER"; then
    zle .accept-line
  else
    zle -M "${_guard_msg}   ↑ 切到英文输入法,改好再回车~"
  fi
}
zle -N accept-line _guard_accept_line

# ④ 电脑说"不认识这个命令"的时候,帮你猜一猜
command_not_found_handler() {
  local cmd=$1 p
  print -u2 "[中文守卫] 电脑不认识「$cmd」这个命令。"
  # 先全变小写(命令几乎都是小写),再把数字 1 换成字母 l,看看是不是一个真命令
  local guess=${${(L)cmd}//1/l}
  # 尾巴上多了标点(比如 1s!),去掉再猜一次
  local bare=${guess//[[:punct:]]/}
  if [[ $guess != $cmd ]] && (( ${+commands[$guess]} )); then
    print -u2 "   是不是想打「$guess」?命令一般全是小写;数字 1 和小写字母 l 也长得很像~"
  elif [[ $bare != $cmd && -n $bare ]] && (( ${+commands[$bare]} )); then
    print -u2 "   是不是想打「$bare」?命令里多了「${cmd//[^[:punct:]]/}」这样的符号;数字 1 和小写字母 l 也长得很像~"
  fi
  for p in cd ls pwd cat mkdir; do
    if [[ $cmd == ${p}?* && -n ${${cmd#$p}//[[:punct:]]/} ]]; then
      print -u2 "   是不是想打「$p ${cmd#$p}」?命令和后面的东西之间要空一格~"
    fi
  done
  return 127
}
