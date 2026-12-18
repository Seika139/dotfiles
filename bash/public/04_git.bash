#!/usr/bin/env bash

# shellcheck disable=SC2034

# git のコマンドの補完ツール(mac用)
# ref : https://qiita.com/NorsteinBekkler/items/a0622ee6a39d08d61b72
# ref : https://smootech.hatenablog.com/entry/2017/02/23/102531

prompt_files=(
  '/opt/homebrew/etc/bash_completion.d/git-prompt.sh'    # Homebrew on M1 Mac
  '/usr/lib/git-core/git-sh-prompt'                      # Linux
  '/c/Program Files/Git/etc/profile.d/git-prompt.sh'     # Git for Windows
  '/usr/share/git/completion/git-prompt.sh'              # その他のLinux系
  '/etc/bash_completion.d/git-prompt.sh'                 # その他のLinux系
  '/usr/local/etc/bash_completion.d/git-prompt.sh'       # その他のLinux系
  '/usr/share/git-core/contrib/completion/git-prompt.sh' # その他のLinux系
)
found=false

for file in "${prompt_files[@]}"; do
  if [ -f "${file}" ]; then
    # shellcheck disable=SC1090
    source "${file}"
    found=true
    break
  fi
done

if [ "${found}" = false ]; then
  warn "git-prompt に必要なファイルが見つかりません(違う場所にある可能性もあります)"
fi

completion_files=(
  '/opt/homebrew/etc/bash_completion.d/git-completion.bash' # Homebrew on macOS
  '/usr/share/bash-completion/completions/git'              # Linux (bash-completion package)
  '/usr/share/git/completion/git-completion.bash'           # Linux (git package)
  '/etc/bash_completion.d/git'                              # 旧来の配置
)

if ! declare -F __git_wrap__git_main >/dev/null 2>&1; then
  for file in "${completion_files[@]}"; do
    if [ -f "${file}" ]; then
      # shellcheck disable=SC1090
      source "${file}"
      break
    fi
  done
fi

if ! declare -F __git_wrap__git_main >/dev/null 2>&1; then
  [[ "${BDOTDIR_SHELL_IS_INTERACTIVE}" == "1" ]] && warn "git 補完スクリプトが読み込めませんでした"
fi

# Gitブランチの状況を*+%で表示
GIT_PS1_SHOWDIRTYSTATE=true
GIT_PS1_SHOWUNTRACKEDFILES=true
GIT_PS1_SHOWSTASHSTATE=true
GIT_PS1_SHOWUPSTREAM=auto

persist_windows_env_var() {
  local var_name="$1"
  local value="$2"
  local inherited="$3"
  [[ -n "${value}" ]] || return 0
  [[ "${OSTYPE}" == msys* || "${OSTYPE}" == cygwin* ]] || return 0
  # Windows のユーザー環境変数はシェル起動時に受け継いでいるので、PowerShell で読み直さずにその値と比べる
  [[ "${inherited}" != "${value}" ]] || return 0
  command -v setx >/dev/null 2>&1 || return 0
  setx "${var_name}" "${value}" >/dev/null 2>&1 || true
}

persist_macos_env_var() {
  local var_name="$1"
  local value="$2"
  [[ -n "${value}" ]] || return 0
  [[ "${OSTYPE}" == darwin* ]] || return 0
  command -v launchctl >/dev/null 2>&1 || return 0

  local current=""
  current="$(launchctl getenv "${var_name}" 2>/dev/null || echo "")"
  if [[ "${current}" != "${value}" ]]; then
    launchctl setenv "${var_name}" "${value}"
  fi
}

set_git_user_env_var() {
  local var_name="$1"
  local value="$2"
  [[ -n "${value}" ]] || return 0

  local inherited="${!var_name:-}"
  export "${var_name}=${value}"
  persist_windows_env_var "${var_name}" "${value}" "${inherited}"
  persist_macos_env_var "${var_name}" "${value}"
}

# git の起動は遅いので、3 つの設定を 1 回の git config でまとめて読む
# 同じキーが複数あるときは git config <key> と同じく最後の値を使う
_bdot_git_user_name="" _bdot_git_user_email="" _bdot_git_user_signingkey=""
while read -r _bdot_key _bdot_value; do
  case "${_bdot_key}" in
  user.name) _bdot_git_user_name="${_bdot_value}" ;;
  user.email) _bdot_git_user_email="${_bdot_value}" ;;
  user.signingkey) _bdot_git_user_signingkey="${_bdot_value}" ;;
  esac
done < <(git config --get-regexp '^user\.(name|email|signingkey)$' 2>/dev/null)

set_git_user_env_var "GIT_USER_NAME" "${_bdot_git_user_name}"
set_git_user_env_var "GIT_USER_EMAIL" "${_bdot_git_user_email}"
set_git_user_env_var "GIT_USER_SIGNINGKEY" "${_bdot_git_user_signingkey}"
unset _bdot_key _bdot_value _bdot_git_user_name _bdot_git_user_email _bdot_git_user_signingkey
