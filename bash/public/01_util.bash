#!/usr/bin/env bash

# 01 : colors
# ref: https://qiita.com/ko1nksm/items/095bdb8f0eca6d327233#256%E8%89%B2

# python のリンター black との競合を回避
echo_black() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;30m$*\033[0m"
  else
    echo -e "\033[00;30m$*\033[0m"
  fi
}

echo_red() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;31m$*\033[0m"
  else
    echo -e "\033[00;31m$*\033[0m"
  fi
}

echo_green() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;32m$*\033[0m"
  else
    echo -e "\033[00;32m$*\033[0m"
  fi
}

echo_yellow() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;33m$*\033[0m"
  else
    echo -e "\033[00;33m$*\033[0m"
  fi
}

echo_blue() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;34m$*\033[0m"
  else
    echo -e "\033[00;34m$*\033[0m"
  fi
}

echo_magenta() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;35m$*\033[0m"
  else
    echo -e "\033[00;35m$*\033[0m"
  fi
}

echo_cyan() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[00;36m$*\033[0m"
  else
    echo -e "\033[00;36m$*\033[0m"
  fi
}

echo_white() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[01;37m$*\033[0m"
  else
    echo -e "\033[01;37m$*\033[0m"
  fi
}

echo_orange() {
  if [[ $1 = '-n' ]]; then
    shift
    echo -ne "\033[38;2;250;180;100m$*\033[0m"
  else
    echo -e "\033[38;2;250;180;100m$*\033[0m"
  fi
}

echo_rgb() {
  local no_newline=false # -n オプションをつけるか否か
  if [[ $1 = '-n' ]]; then
    no_newline=true
    shift
  fi

  local red=255
  local green=255
  local blue=255
  local text=""
  for color in red green blue; do
    if is_integer "$1"; then
      eval "${color}=$1"
      shift
    fi
  done
  text="$*"

  if "${no_newline}"; then
    echo -ne "\033[38;2;${red};${green};${blue}m${text}\033[0m"
  else
    echo -e "\033[38;2;${red};${green};${blue}m${text}\033[0m"
  fi
}

is_integer() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

# 02 : logging

now() {
  date +'%Y-%m-%d_%H:%M:%S'
}

log() {
  if [[ $# -lt 1 ]]; then
    error "Argument Error: too few arguments"
    error "Usage: log LOGLEVEL message"
    return 1
  fi
  case $1 in
  verbose | debug | success | info | notice | warn | error)
    local label=$1
    shift
    ;;
  *)
    error "Argument Error: unknown LOGLEVEL $1"
    error "Usage: log LOGLEVEL message"
    return 1
    ;;
  esac
  local filler="*******" # 固定したい文字数分用意

  # ラベルとドットを結合し、先頭から7文字分だけ切り出す
  local final_label="${filler}${label}"
  final_label="${final_label: -7}"

  echo "$(now) [${final_label}]: $*"
}

# RFC 5424 を参考にしてログレベルを定める
# RFC 5424 は 0~ 7 まで
# GCP や Android では別のログレベルが設定されている
#
# 0: Emergency     - OS, カーネルが使用不可(ここでは利用しない)
# 1: Alert         - DBの破損など直ちに対処が必要(ここでは利用しない)
# 2: Critical      - HDDなど損傷など危険な状態(ここでは利用しない)
# 3: Error         - 一般的なエラー
# 4: Warning       - リソース逼迫や設定の不備などの警告（動作はする）
# 5: Notice        - 注意が必要な正常状態（設定変更、重要なサービスの再起動など）
# 6: Informational - ユーザーのログイン、処理完了の記録などの情報
# 7: Debug         - 開発用の詳細なトレースログ
# 8: Verbose       - 最も詳細

verbose() {
  echo_rgb 110 110 110 "$(log verbose "$@")"
}

debug() {
  echo_rgb 160 190 255 "$(log debug "$@")"
}

success() {
  echo_green "$(log success "$@")"
}

info() {
  echo_rgb 160 255 190 "$(log info "$@")"
}

notice() {
  echo_yellow "$(log notice "$@")"
}

warn() {
  echo_orange "$(log warn "$@")"
}

error() {
  echo_red "$(log error "$@")" 1>&2
}

# error 0
# warn 1
# notice 2
# info 3
# success 4
# debug 5
# verbose 6

# 03 : executable
# コマンドが実行可能なら 0 を、そうでなければ 1 を返す

# >/dev/null 2>&1 → 標準エラー出力を標準出力にマージして /dev/null に捨てる
# https://qiita.com/ritukiii/items/b3d91e97b71ecd41d4ea

executable() {
  if [[ $# -ne 1 ]]; then
    error "executable : requires only 1 argument"
    return 1
  fi
  type "$1" >/dev/null 2>&1
}

# 04 : add path
# PATHは先にある方が優先されることに留意する

add_path() {
  if [[ $# -ne 1 ]]; then
    error "add_path : requires only 1 argument" >&2
    return 1
  fi

  local dir="$1"

  if [[ ! -d "$dir" ]]; then
    error "add_path : $dir is not a valid directory" >&2
    return 1
  fi

  # 相対パスの絶対化と末尾スラッシュの除去を兼ねる
  dir=$(CDPATH='' cd -- "$dir" && pwd) || {
    error "add_path : failed to resolve $dir" >&2
    return 1
  }

  case ":$PATH:" in
  *":$dir:"*) ;;
  *) export PATH="$dir:${PATH}" ;;
  esac

  [[ "${BDOTDIR_SHELL_IS_INTERACTIVE}" == "1" ]] && echo "Added to PATH: $dir"
}

# 2026-08-12 git-secrets をインストールしたので PATH に追加する
if [[ -d "$HOME/.git-secrets" ]]; then
  add_path "$HOME/.git-secrets"
fi

# 05 : absolute_path
# 任意のファイルの絶対パスを取得する
# ref : https://maku77.github.io/linux/path/absolute-path-of-file.html

abs_path() {
  if [[ $# -ne 1 ]]; then
    error "abs_path : requires only 1 argument"
    return 1
  fi
  # 親ディレクトリがなければ cd のエラーを標準エラー出力に出し、間違ったパスを返さずに失敗する
  local dir
  dir="$(CDPATH='' cd -- "$(dirname -- "$1")" && pwd)" || return 1
  printf '%s/%s\n' "${dir}" "$(basename "$1")"
}

# 外部コマンドが出力するシェル初期化スクリプトを 1 日 1 回だけ生成し、キャッシュファイルのパスを _bdot_cache_file に入れる
# 起動のたびに gh completion などのプロセスを起動しないためのもの。読み込みは呼び出し側で source する
# （関数の中で source すると、読み込んだスクリプトの declare や local がこの関数のローカル変数になるため）
# 使い方: _bdot_cache_init_script <キャッシュ名> <コマンド> [引数...] && source "${_bdot_cache_file}"
# 今すぐ作り直したいときは ~/.cache/bdot を消す
_bdot_cache_init_script() {
  local name="$1"
  shift
  local dir="${XDG_CACHE_HOME:-${HOME}/.cache}/bdot"
  local today
  # printf の %(...)T は bash 4.2 以降の組み込み機能。macOS 標準の bash 3.2 では date を使う
  printf -v today '%(%Y%m%d)T' -1 2>/dev/null || today="$(date +%Y%m%d)"
  _bdot_cache_file="${dir}/${name}.${today}.bash"
  [[ -s "${_bdot_cache_file}" ]] && return 0

  [[ -d "${dir}" ]] || mkdir -p "${dir}" || return 1
  local tmp="${_bdot_cache_file}.$$"
  # 生成に失敗したとき（WSL で Docker Desktop が止まっている docker など）は、キャッシュを残さずに失敗を返す
  if ! "$@" >"${tmp}" 2>/dev/null || [[ ! -s "${tmp}" ]]; then
    rm -f "${tmp}"
    return 1
  fi
  mv -f "${tmp}" "${_bdot_cache_file}"
  local old
  for old in "${dir}/${name}".*.bash; do
    [[ "${old}" == "${_bdot_cache_file}" ]] || rm -f "${old}"
  done
}
