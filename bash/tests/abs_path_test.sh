#!/usr/bin/env bash
# public/01_util.bash の abs_path が、絶対パスを返すか、親ディレクトリがないときに間違ったパスを返さず失敗するかを確認する。
#
# 実行: bash bash/tests/abs_path_test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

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

mkdir -p "${WORK}/dir/sub" "${WORK}/other/sub"
WORK="$(cd "${WORK}" && pwd)"
cd "${WORK}/dir"

[[ "$(abs_path sub/file.txt)" == "${WORK}/dir/sub/file.txt" ]] || fail "相対パスを絶対パスにできない"
[[ "$(abs_path "${WORK}/dir/sub")" == "${WORK}/dir/sub" ]] || fail "絶対パスがそのまま返らない"
# CDPATH に同じ名前のディレクトリがあっても、カレントディレクトリからの相対パスとして扱う
out="$(CDPATH="${WORK}/other" abs_path sub/file.txt)"
[[ "${out}" == "${WORK}/dir/sub/file.txt" ]] || fail "CDPATH があると結果が変わる: ${out}"

if out="$(abs_path "${WORK}/missing/file.txt" 2>"${WORK}/err")"; then
  fail "親ディレクトリがないのに成功を返した"
fi
[[ -z "${out}" ]] || fail "親ディレクトリがないのにパスを出力した: ${out}"
[[ -s "${WORK}/err" ]] || fail "親ディレクトリがないのにエラーを表示しなかった"

if ((fail_count > 0)); then
  exit 1
fi
printf 'OK abs_path_test\n'
