#!/usr/bin/env bash

#MISE description="Dagu の起動確認・起動・終了を管理する"
#MISE quiet=true
#USAGE arg "[subcommand]" help="実行するサブコマンド" {
#USAGE   choices "status" "start" "stop"
#USAGE }

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

# shellcheck source=mise/tasks/common.sh
# shellcheck disable=SC1091
source "${ROOT_DIR}/mise/tasks/common.sh"

SUBCOMMANDS=(
  $'status\tDagu の起動状態（タスク・プロセス・Web UI）を確認する'
  $'start\tDagu をバックグラウンド起動する'
  $'stop\t稼働中の Dagu を停止する'
)
SUBCOMMAND_NAMES=()
for subcommand_entry in "${SUBCOMMANDS[@]}"; do
  SUBCOMMAND_NAMES+=("${subcommand_entry%%$'\t'*}")
done

subcommand=$(subcommand_or_fail "${usage_subcommand:-}" "${SUBCOMMAND_NAMES[@]}") || exit 1

is_windows() {
  case "${OSTYPE:-}" in
  msys* | cygwin* | win32*) return 0 ;;
  *) return 1 ;;
  esac
}

run_windows() {
  local script_path="${ROOT_DIR}/mise/scripts/dagu.ps1"
  if command -v cygpath >/dev/null 2>&1; then
    script_path="$(cygpath -w "$script_path")"
  fi
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$script_path" -Action "$subcommand"
}

run_unix() {
  local health_url="http://127.0.0.1:8080/health"
  case "$subcommand" in
  status)
    if pgrep -af 'dagu (start-all|server|scheduler)' >/dev/null 2>&1; then
      echo "Process (dagu): Running"
      pgrep -af 'dagu (start-all|server|scheduler)'
    else
      echo "Process (dagu): Stopped"
    fi
    if curl -fsS --max-time 2 "$health_url" >/dev/null 2>&1; then
      echo "Web UI (${health_url}): OK"
    else
      echo "Web UI (${health_url}): Unreachable"
    fi
    ;;
  start)
    if pgrep -f 'dagu (start-all|server|scheduler)' >/dev/null 2>&1; then
      echo "Dagu is already running."
      return 0
    fi
    nohup dagu start-all >/dev/null 2>&1 &
    echo "Dagu started (PID: $!)."
    ;;
  stop)
    if pkill -f 'dagu (start-all|server|scheduler)' >/dev/null 2>&1; then
      echo "Dagu stopped."
    else
      echo "Dagu is not running."
    fi
    ;;
  *)
    print_red "[Error] Unknown Subcommand '$subcommand'"$'\n' >&2
    exit 1
    ;;
  esac
}

if is_windows; then
  run_windows
else
  run_unix
fi
