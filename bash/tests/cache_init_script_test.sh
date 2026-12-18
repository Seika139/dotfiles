#!/usr/bin/env bash
# public/01_util.bash の _bdot_cache_init_script が、初期化スクリプトを 1 日 1 回だけ生成して再利用するかを確認する。
#
# 実行: bash bash/tests/cache_init_script_test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export XDG_CACHE_HOME="${WORK}/cache"

# 01_util.bash は読み込み時に PATH の追加なども行い、その戻り値が set -e に引っかかるので、読み込む間だけ外す
set +eu
# shellcheck disable=SC1091
source "${TEST_DIR}/../public/01_util.bash"
set -eu

fail_count=0
fail() {
  printf 'FAIL %s\n' "$1"
  fail_count=$((fail_count + 1))
}

calls="${WORK}/calls"
gen() {
  printf 'x\n' >>"${calls}"
  printf 'GENERATED=%s\n' "$1"
}

# 初回は生成して、そのファイルを読み込める
_bdot_cache_init_script sample gen one || fail "初回の生成が失敗した"
GENERATED=""
# shellcheck disable=SC1090,SC2154
source "${_bdot_cache_file}"
[[ "${GENERATED}" == one ]] || fail "生成した内容を読み込めない: ${GENERATED}"

# 同じ日の 2 回目はコマンドを実行しない
_bdot_cache_init_script sample gen two || fail "2 回目が失敗した"
[[ "$(wc -l <"${calls}")" -eq 1 ]] || fail "2 回目にもコマンドを実行した"

# 前日以前のキャッシュは作り直すときに消す
old="${XDG_CACHE_HOME}/bdot/sample.20000101.bash"
printf 'GENERATED=old\n' >"${old}"
rm -f "${_bdot_cache_file}"
_bdot_cache_init_script sample gen three || fail "作り直しが失敗した"
[[ ! -e "${old}" ]] || fail "古いキャッシュが残っている"

# 失敗したコマンドや空の出力はキャッシュを残さずに失敗を返す
if _bdot_cache_init_script broken false; then fail "失敗したコマンドで成功を返した"; fi
if _bdot_cache_init_script empty true; then fail "空の出力で成功を返した"; fi
leftover="$(find "${XDG_CACHE_HOME}/bdot" -name 'broken.*' -o -name 'empty.*')"
[[ -z "${leftover}" ]] || fail "失敗時のファイルが残っている: ${leftover}"

if ((fail_count > 0)); then
  exit 1
fi
printf 'OK cache_init_script_test\n'
