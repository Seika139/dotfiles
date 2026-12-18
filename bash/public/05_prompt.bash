#!/usr/bin/env bash

# プロンプトの色や表示内容の設定
# .active-profile の値に応じて配色テーマを切り替える

# Windows の GitBash はプロセス起動が遅いので、git を使わず .git/HEAD からブランチ名だけを読んで _bdot_git_ps1 に入れる
# shortcut: GIT_DIR 指定やベアリポジトリは表示しない。必要になったら git symbolic-ref に戻す
function light__git_ps1() {
  _bdot_git_ps1=""
  local dir="$PWD" git_dir="" line=""
  while [[ -n "$dir" ]]; do
    if [[ -d "${dir}/.git" ]]; then
      git_dir="${dir}/.git"
      break
    elif [[ -f "${dir}/.git" ]]; then
      # worktree や submodule では .git が "gitdir: <path>" を書いたファイルになる
      IFS= read -r line <"${dir}/.git" || [[ -n "$line" ]] || return 0
      git_dir="${line#gitdir: }"
      git_dir="${git_dir%$'\r'}"
      [[ "$git_dir" == /* || "$git_dir" == [A-Za-z]:* ]] || git_dir="${dir}/${git_dir}"
      break
    fi
    dir="${dir%/*}"
  done
  [[ -n "$git_dir" && -f "${git_dir}/HEAD" ]] || return 0

  line=""
  IFS= read -r line <"${git_dir}/HEAD" || [[ -n "$line" ]] || return 0
  line="${line%$'\r'}"
  # detached HEAD はブランチ名がないので、従来どおり何も表示しない
  [[ "$line" == "ref: refs/heads/"* ]] || return 0
  _bdot_git_ps1="[${line#ref: refs/heads/}]" # 省略版と一目で分かるようにブラケットを使用
}

# OS は起動中に変わらないので、プロンプトごとにサブシェルを起動しないよう読み込み時に 1 回だけ判定する
if is_mingw; then
  _bdot_prompt_is_mingw=1
else
  _bdot_prompt_is_mingw=0
fi

function _bdot_build_ps1() {
  # .active-profile からプロファイル名を読み取る
  local profile_file="${DOTPATH:-$HOME/dotfiles}/.active-profile"
  local profile="default"
  if [[ -f "$profile_file" ]]; then
    local _val
    _val=$(<"$profile_file")
    _val="${_val#"${_val%%[![:space:]]*}"}"
    _val="${_val%"${_val##*[![:space:]]}"}"
    [[ -n "$_val" ]] && profile="$_val"
  fi
  local c_user c_time c_dir c_git

  # 先頭の 1; は太字を示す
  case "$profile" in
  cg-m2-mac)
    c_user='\[\e[40;92m\]'
    c_time='\[\e[95m\]'
    c_dir='\[\e[93m\]'
    c_git='\[\e[1;32m\]'
    ;;
  hm-m1-mac)
    c_user='\[\e[40;96m\]'
    c_time='\[\e[94m\]'
    c_dir='\[\e[38;5;183m\]'
    c_git='\[\e[1;36m\]'
    ;;
  wsl-ubuntu)
    c_user='\[\e[38;5;220m\]'
    c_time='\[\e[38;5;214m\]'
    c_dir='\[\e[38;5;228m\]'
    c_git='\[\e[1;33m\]'
    ;;
  win-15034)
    c_user='\[\e[35m\]'
    c_time='\[\e[38;5;213m\]'
    c_dir='\[\e[38;5;123m\]'
    c_git='\[\e[1;35m\]'
    ;;
  xsv*)
    c_user='\[\e[38;5;0;48;5;210m\]'
    c_time='\[\e[38;5;0;48;5;209m\]'
    c_dir='\[\e[38;5;0;48;5;208m\]'
    c_git='\[\e[1;38;5;202m\]'
    ;;
  *)
    c_user='\[\e[40;92m\]'
    c_time='\[\e[95m\]'
    c_dir='\[\e[93m\]'
    c_git='\[\e[1;32m\]'
    ;;
  esac

  local user_part="${c_user}\u@\h"
  local time_part="${c_time}\t"
  local dir_part="${c_dir}\w\[\e[49m\]"
  local git_part=""
  local sep=' '
  local last_part='\[\e[0m\]\n$ '

  # shellcheck disable=SC2016
  if [[ "${_bdot_prompt_is_mingw}" == 1 ]]; then
    # ブランチ名を PS1 に直接埋め込むと $(...) を含む名前が実行されるので、変数の参照として書く
    light__git_ps1
    git_part="${c_git}"'${_bdot_git_ps1}'
  elif executable __git_ps1; then
    git_part="${c_git}"'`__git_ps1 "(%s)"`'
  fi

  PS1="${user_part}"
  PS1+="${sep}${time_part}"
  PS1+="${sep}${dir_part}"
  PS1+="${sep}${git_part}"
  PS1+="${last_part}"

  export PS1
}

# PROMPT_COMMAND に登録（既存値があれば末尾に追加）
if [[ -z "${PROMPT_COMMAND}" ]]; then
  PROMPT_COMMAND="_bdot_build_ps1"
else
  PROMPT_COMMAND="${PROMPT_COMMAND};_bdot_build_ps1"
fi
