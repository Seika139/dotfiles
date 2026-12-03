#!/usr/bin/env bash

#MISE description="Orca のキーバインドを同期・解除・比較する"
#USAGE arg "[command]" help="status は状態と差分を表示、sync はリンク化、unsync は解除。省略時は fzf で選択" {
#USAGE   choices "status" "sync" "unsync"
#USAGE }

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

subcommand="${usage_command:-}"
if [[ -z "$subcommand" ]]; then
  # shellcheck source-path=SCRIPTDIR
  # shellcheck source=../../../mise/tasks/common.sh
  # shellcheck disable=SC1091
  source "$ROOT_DIR/../mise/tasks/common.sh"

  command_hint='mise run orca-keybindings status のようにサブコマンドを指定してください。'
  if ! is_tty || ! require_fzf; then
    printf '%s\n' '対話選択には端末と fzf が必要です。' "$command_hint" >&2
    exit 1
  fi

  # fzf の既定オプションで選択が自動確定しないようにする。
  subcommand=$(printf '%s\n' status sync unsync |
    FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE='' fzf --height=8 --layout=reverse --prompt='サブコマンドを選択 > ') || {
    fzf_status=$?
    case "$fzf_status" in
    1 | 130) exit 0 ;;
    esac
    printf 'fzf で選択できませんでした（終了コード %s）。\n%s\n' "$fzf_status" "$command_hint" >&2
    exit "$fzf_status"
  }

  case "$subcommand" in
  status | sync | unsync) ;;
  *)
    printf '%s\n' 'fzf の選択結果が無効です。' "$command_hint" >&2
    exit 1
    ;;
  esac
fi

python_command=python
if ! command -v "$python_command" >/dev/null; then
  python_command=python3
fi
exec "$python_command" mise/scripts/orca_keybindings.py "$subcommand"
