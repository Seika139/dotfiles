#!/usr/bin/env bash

#MISE description="接続しているディスクの種類（SSD / HDD）とドライブ・マウント先を OS を問わず表示する"
#MISE quiet=true

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

# WSL の lsblk は仮想ディスクしか見えないため、ホストの物理ディスクは powershell.exe で確認する
uses_powershell() {
  case "${OSTYPE:-}" in
  msys* | cygwin* | win32*) return 0 ;;
  esac
  [ -n "${WSL_DISTRO_NAME:-}" ] && command -v powershell.exe >/dev/null 2>&1
}

run_powershell() {
  local script_path="${ROOT_DIR}/mise/scripts/disk.ps1"
  if command -v cygpath >/dev/null 2>&1; then
    script_path="$(cygpath -w "$script_path")"
  elif command -v wslpath >/dev/null 2>&1; then
    script_path="$(wslpath -w "$script_path")"
  fi
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$script_path"
}

run_macos() {
  local disk device
  for disk in $(diskutil list physical | awk '/^\/dev\//{print $1}'); do
    diskutil info "$disk" | grep -E 'Device / Media Name|Solid State|Protocol' || true
    diskutil list "$disk"
    # APFS のボリュームは物理ディスクではなくコンテナ（Container diskN）側に属するため、両方のマウント先を拾う
    echo "   Mount points:"
    for device in "$disk" $(diskutil list "$disk" | awk '{ for (i = 1; i < NF; i++) if ($i == "Container") print "/dev/" $(i + 1) }'); do
      mount | grep "^${device}s[0-9]" | sed 's/^/   /' || true
    done
  done
  echo "Solid State: Yes = SSD、No = HDD。機器によってはこの項目が表示されない。"
}

run_linux() {
  lsblk -e 7 -o NAME,MODEL,SIZE,ROTA,TRAN,TYPE,MOUNTPOINT
  echo "ROTA: 0 = 非回転式（SSD など）、1 = 回転式（HDD など）。仮想ディスクや一部の USB 機器では正しく判別できない。"
}

if uses_powershell; then
  run_powershell
elif [ "$(uname -s)" = "Darwin" ]; then
  run_macos
else
  run_linux
fi
