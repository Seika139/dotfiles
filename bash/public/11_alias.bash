#!/usr/bin/env bash

# lessのオプション設定 SEE : https://qiita.com/delphinus/items/b04752bb5b64e6cc4ea9
export LESS="-g -i -M -R -S -W"

function less_lf() {
  # Linux は改行コードが LF だが windows は改行コードが CR + LFのため
  # windows で less を実行すると ^M がたくさん表示されることがある
  # そのための対応策
  if is_win; then
    # 引数がある場合はファイルとして扱い、ない場合は標準入力を使う
    if [[ -n "$1" ]]; then
      sed s/^M//g "$1" | less "$LESS"
    else
      sed s/^M//g | less "$LESS"
    fi
  else
    if [[ -n "$1" ]]; then
      less "$LESS" "$1"
    else
      less "$LESS"
    fi
  fi
}

# ls にデフォルトで色をつける
# 2025.09.03 追記: brewでインストールしたezaを使用
if command -v eza &>/dev/null; then
  alias l='eza'
  alias ls='eza'
  alias ll="eza -goal -h --git --time-style='+%y-%m-%d %H:%M'"
else
  alias ls='ls -GF --color=auto'
  alias ll="ls -al --color=auto"
fi
export LSCOLORS=cxfxgxdxbxegedabagacad
# [Terminal.appでlsのファイル色を変える - by edvakf in hatena](https://edvakf.hatenadiary.org/entry/20080413/1208042916)
# [Terminalで「ls」したら「ls -G」が実行されるようにして、色も設定する。 - taoru's memo](https://taoru.hateblo.jp/entry/20120418/1334713778)

# grepの検索条件に該当する部分にデフォルトで色を付ける。GREP_OPTIONS は非推奨になったのでエイリアスで対応した
# 2025.09.03 追記: brewでインストールしたripgrepを使用
if command -v rg &>/dev/null; then
  # --glob '!.git' を追加して、.gitディレクトリを"絶対に"検索しないようにする
  # -S/--smart-case を追加して、賢い大文字小文字の区別を有効にする
  # 2-26.0210 追記: AI が grep の使用方法を誤るのでエイリアスは使わない
  # alias grep='rg --color=auto --glob "!.git" -S'

  # 全てのファイル（隠しファイルや.gitignoreも）を検索するエイリアスを追加
  alias rga='rg -uuu'
else
  # alias grep='grep --color=auto'
  alias fgrep='fgrep --color=auto'
  alias egrep='egrep --color=auto'
fi
# grep エイリアスが設定されている場合は解除する
if alias | grep -q 'alias grep='; then unalias grep; fi

# 渡された全ての文字列を「順不同で全て含む」ことを表す正規表現を生成する
# 例: regex_and "TODO" "FIXME"            -> "TODO.*FIXME|FIXME.*TODO"
# 例: rg -t md "$(regex_and TODO FIXME)" bash/
# 引数の全順列を生成するため、引数が多いと長さが階乗的に増える点に注意
regex_and() {
  local -r max_args=6
  if (($# > max_args)); then
    printf 'regex_and: too many args (%d > %d). Use a pipeline instead: rg pat1 | rg pat2 | ...\n' "$#" "$max_args" >&2
    return 1
  fi

  case $# in
  0) return 0 ;;
  1)
    printf '%s' "$1"
    return 0
    ;;
  esac

  local result="" pivot sub i j
  local -a rest

  for ((i = 1; i <= $#; i++)); do
    pivot="${!i}"
    rest=()
    for ((j = 1; j <= $#; j++)); do
      ((j != i)) && rest+=("${!j}")
    done
    sub=$(regex_and "${rest[@]}")
    [[ -n $result ]] && result+="|"
    # 残りが2要素以上なら sub は "x|y" を含むため (?:...) で囲む
    if ((${#rest[@]} >= 2)); then
      result+="${pivot}.*(?:${sub})"
    else
      result+="${pivot}.*${sub}"
    fi
  done
  printf '%s' "$result"
}

# 渡された文字列のいずれかにマッチする正規表現を生成する
# 例: regex_or "TODO" "FIXME" -> "TODO|FIXME"
regex_or() {
  (($# == 0)) && return 0
  local IFS='|'
  printf '%s' "$*"
}

# cat を bat に置き換える
if command -v bat &>/dev/null; then
  alias cat='bat --paging=never --style=plain'

  # コマンドの用途を調べるときに `xxx -h | bah` とすると見やすくなる
  alias bah='bat --plain -l=help'
fi

# gnu-sed (gsed) がインストールされている場合は sed を gsed で上書きする
if command -v gsed &>/dev/null; then
  alias sed='gsed'
fi

# 2026.01.24 追記: brew でインストールした zoxide を使用
if command -v zoxide &>/dev/null && _bdot_cache_init_script zoxide-init-hook-none zoxide init bash --hook none; then
  # 標準のフックはプロンプトごとに cygpath を起動して遅いので、$PWD が変わったときだけ記録する
  # shellcheck disable=SC1090,SC2154
  source "${_bdot_cache_file}"
  _bdot_zoxide_hook() {
    local -r retval="$?"
    if [[ "${_bdot_zoxide_oldpwd:-}" != "${PWD}" ]]; then
      _bdot_zoxide_oldpwd="${PWD}"
      [[ -o history ]] && command zoxide add -- "$(__zoxide_pwd)"
    fi
    return "${retval}"
  }
  if [[ "${PROMPT_COMMAND:-}" != *_bdot_zoxide_hook* ]]; then
    PROMPT_COMMAND="${PROMPT_COMMAND:+${PROMPT_COMMAND%;};}_bdot_zoxide_hook"
  fi
fi

# 補完設定: miseの補完を設定（シンプルな代替方法）
alias m='mise run'
if command -v mise &>/dev/null; then
  if _bdot_cache_init_script mise-completion mise completion bash; then
    # shellcheck disable=SC1090,SC2154
    source "${_bdot_cache_file}"
  fi

  # miseの基本的な補完（タスク名のみ）
  _mise_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local tasks
    tasks=$(mise tasks --no-header 2>/dev/null | awk '{print $1}')
    # shellcheck disable=SC2207
    IFS=$'\n' COMPREPLY=($(compgen -W "$tasks" -- "$cur"))
    unset IFS
  }
  complete -F _mise_complete m
  complete -F _mise_complete mise
fi

# AWS CLI の補完を有効化する
aws_completer_path="$(which aws_completer 2>/dev/null || true)"
if [[ -f "$aws_completer_path" ]]; then
  complete -C "$aws_completer_path" aws
elif command -v aws >/dev/null 2>&1; then
  # aws コマンドが存在する場合でも、aws_completer が見つからないことがある場合は警告を表示
  echo "Warning: aws command found, but aws_completer is missing."
  echo "Please ensure AWS CLI is properly installed."
fi

# Claude Code のエイリアス
alias cc='claude --dangerously-skip-permissions'
alias cco='claude --dangerously-skip-permissions --agent Orchestrator'
# Codex CLI のエイリアス
alias xx='codex --yolo'

# rsync を利用して2ディレクトリ間で差分があるファイル名だけを表示する関数
rd() {
  local input_opt=""
  local OPTIND

  # オプション解析
  while getopts "ct" opt; do
    case "$opt" in
    c) input_opt="-c" ;; # チェックサムで比較
    t) input_opt="-t" ;; # タイムスタンプも比較
    *) input_opt="" ;;   # デフォルト
    esac
  done
  shift $((OPTIND - 1))

  # 引数チェック
  if [ $# -ne 2 ]; then
    echo "Usage: rd [-c|-t] <source_dir> <dest_dir>"
    return 1
  fi

  # 末尾スラッシュの処理
  local src="${1%/}/"
  local dest="${2%/}/"

  echo -n "# Comparing   : "
  echo_blue -n "$src"
  echo_blue -n " and "
  echo_blue "$dest"

  # 比較モードの表示
  local compare_opt=""
  echo -n "# Compare Mode: "
  if [ "$input_opt" = "-c" ]; then
    compare_opt="-c"
    echo_blue "Checksum comparison (Slow but accurate)"
  elif [ "$input_opt" = "-t" ]; then
    echo_blue "Size and Modification time"
  else
    compare_opt="--size-only"
    echo_blue "Size-only comparison (Fast)"
  fi

  # -i を含めると詳細が分かりますが、ファイル名のみなら %n で十分です
  echo_yellow "# rsync -rn $compare_opt --out-format=\"%n\" \"$src\" \"$dest\""
  rsync -rn $compare_opt --out-format="%n" "$src" "$dest"
}

sd() {
  # dotfiles を速攻で更新する
  if [[ -n "${DOTPATH:-}" && -d "${DOTPATH}" ]]; then
    (
      cd "${DOTPATH}" || return 1
      git pull origin main --ff-only
    )
    source "${HOME}/.bash_profile"
  else
    echo_red "Error: DOTPATH is not set or directory does not exist."
    return 1
  fi
}

append_to_unique_sorted_file() (
  # ソートすべきファイルに対して値を追加するときに使う
  # `#` でコメントアウトされている行はソートの対象外になる
  # -f をつけるとソート時に大文字小文字を区別しない
  set -o pipefail

  local -a sort_options=(-u)
  case "${1:-}" in
  -h | --help)
    echo "Usage: append_to_unique_sorted_file [-f|--ignore-case] <file> [values...]"
    return 0
    ;;
  -f | --ignore-case)
    sort_options+=(-f)
    shift
    ;;
  esac

  if [[ "${1:-}" == -- ]]; then
    shift
  fi

  if [[ ! -f "${1:-}" ]]; then
    printf '%s\n' '第1引数には既存のファイルを指定してください' >&2
    return 1
  fi

  local file="$1"
  shift

  local tmp_dir
  tmp_dir=$(mktemp -d) || return 1
  trap 'rm -rf -- "$tmp_dir"' EXIT

  {
    awk '1' <"$file" || return 1
    if (($# > 0)); then
      printf '%s\n' "$@" || return 1
    fi
  } >"$tmp_dir/input" || return 1

  {
    awk '/^#/' <"$tmp_dir/input" &&
      awk '!/^#/' <"$tmp_dir/input" | sort "${sort_options[@]}"
  } >"$tmp_dir/output" || return 1

  cat "$tmp_dir/output" >"$file"
)
