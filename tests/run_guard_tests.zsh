#!/usr/bin/env zsh
# zh-guard 规则层回归测试：引号与转义（v0.1.3 候选）
# 用法：zsh tests/run_guard_tests.zsh
# 说明：zh-guard.zsh 首行有 interactive 守卫；非交互测试时只在临时副本里移除那一行，
#       不改产品文件。真实交互入口另外由 tests/interactive_smoke.py 验证。
set -u
here=${0:A:h}
root=${here:h}
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
sed '/^\[\[ -o interactive \]\] || return 0/d' "$root/zh-guard.zsh" > "$tmp"
source "$tmp"

pass=0
fail=0
while IFS='|' read -r name want line; do
  [ -z "${name:-}" ] && continue
  _guard_msg=''
  if _guard_check "$line"; then got=NO_FLAG; else got=FLAG; fi
  if [[ $got == $want ]]; then
    (( pass++ ))
    print -r -- "PASS  $name"
  else
    (( fail++ ))
    print -r -- "FAIL  $name   want=$want got=$got  line=$line"
    print -r -- "      msg=${_guard_msg:-<empty>}"
  fi
done <<'CASES'
B01 全角括号|FLAG|ls（x
B02 大写命令|FLAG|CD
B03 文件名含全角括号（已知限制）|FLAG|ls 报告（最终）.pdf
B04 正常命令|NO_FLAG|echo ok
E01 双引号内全角空格|NO_FLAG|echo "a　b"
E02 双引号内转义双引号后的全角空格|NO_FLAG|echo "a\"　b"
E03 偶数反斜杠闭合引号后外部全角空格|FLAG|echo "a\\"　b"
E04 转义反斜杠+转义引号内全角空格|NO_FLAG|echo "a\\\"　b"
E05 转义引号后真实闭合，外部全角空格|FLAG|echo "a\"b"　c"
E06 单引号内全角空格|NO_FLAG|echo 'a　b'
E07 单引号闭合后外部全角空格|FLAG|echo 'a'　b
E08 双引号内单引号|NO_FLAG|echo "it's　ok"
E09 单引号内双引号|NO_FLAG|echo 'say "hi"　now'
E10 双引号内转义引号后全角空格|NO_FLAG|echo "a\"b　c"
E11 无引号全角空格|FLAG|echo　hi
E12 相邻引号内全角空格|NO_FLAG|echo "a""　"b"
E13 单引号内反斜杠不是转义，闭合后外部全角空格|FLAG|echo 'a\'　b
E14 双引号内转义反斜杠后全角空格|NO_FLAG|echo "a\\　b"
E15 引号外转义双引号不开启字符串|FLAG|echo \"　\"
E16 引号外转义单引号不开启字符串|FLAG|echo \'　'
E17 双引号内转义美元符|NO_FLAG|echo "a\$　b"
E18 引号闭合后外部全角空格|FLAG|echo "a"b　c"
E19 两段单引号之间的全角空格|FLAG|echo 'a'　'b'
E20 双引号内含单引号|NO_FLAG|echo "a'　b"
E21 单引号内含双引号|NO_FLAG|echo 'a"　b'
E22 四个反斜杠后全角空格仍在双引号内|NO_FLAG|echo "a\\\\　b"
E23 两个反斜杠转义后外部全角空格|FLAG|echo \\　
E24 双引号内转义引号+单引号混合|NO_FLAG|echo "a\"x'　y"
E25 双引号内转义引号后中文逗号|NO_FLAG|echo "a\"，b"
E26 转义引号后真实闭合，外部中文逗号|FLAG|echo "a\"b"，c"
E27 双引号前 1 个连续反斜杠后的全角空格|NO_FLAG|echo "a\"　b"
E28 双引号前 2 个连续反斜杠后的全角空格|FLAG|echo "a\\"　b"
E29 双引号前 3 个连续反斜杠后的全角空格|NO_FLAG|echo "a\\\"　b"
E30 双引号前 4 个连续反斜杠后的全角空格|FLAG|echo "a\\\\"　b"
E31 双引号前 5 个连续反斜杠后的全角空格|NO_FLAG|echo "a\\\\\"　b"
E32 双引号前 6 个连续反斜杠后的全角空格|FLAG|echo "a\\\\\\"　b"
CASES
print -r -- "TOTAL  PASS=$pass  FAIL=$fail"
(( fail == 0 ))
