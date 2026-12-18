#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2154 # $(...) は実行させない文字列として書いている。_bdot_git_ps1 は 05_prompt.bash が設定する
# public/05_prompt.bash の light__git_ps1 が、git を起動せずに読んだブランチ名を git と同じ結果で返すかを確認する。
# あわせて、ブランチ名に含まれる $(...) がプロンプトの表示で実行されないことを確認する。
#
# 実行: bash bash/tests/prompt_test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

# 利用者の git 設定（署名やフック）の影響を受けないようにする
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
git_q() { git -c user.name=test -c user.email=test@example.com "$@" >/dev/null 2>&1; }

# 05_prompt.bash は 02_system.bash の is_mingw を読み込み時に呼ぶので、ここでは結果だけ差し替える
is_mingw() { return 0; }
PROMPT_COMMAND=""
# shellcheck disable=SC1091
source "${TEST_DIR}/../public/05_prompt.bash"

fail_count=0
expect() {
  local label="$1" dir="$2" want="$3"
  (cd "${dir}" && light__git_ps1 && [[ "${_bdot_git_ps1}" == "${want}" ]]) && return 0
  local got
  got="$(cd "${dir}" && light__git_ps1 && printf '%s' "${_bdot_git_ps1}")"
  printf 'FAIL %s: want=%q got=%q\n' "${label}" "${want}" "${got}"
  fail_count=$((fail_count + 1))
}

mkdir -p "${WORK}/outside" "${WORK}/repo"
git_q -C "${WORK}/repo" init -b main
git_q -C "${WORK}/repo" commit --allow-empty -m init
mkdir -p "${WORK}/repo/sub/deep"

expect "リポジトリの外" "${WORK}/outside" ""
expect "リポジトリ直下" "${WORK}/repo" "[main]"
expect "サブディレクトリ" "${WORK}/repo/sub/deep" "[main]"

git_q -C "${WORK}/repo" switch -c feature/a-b
expect "スラッシュを含むブランチ" "${WORK}/repo" "[feature/a-b]"

git_q -C "${WORK}/repo" worktree add -b wt-branch "${WORK}/wt"
expect "worktree（.git がファイル）" "${WORK}/wt" "[wt-branch]"

git_q -C "${WORK}/repo" switch --detach
expect "detached HEAD" "${WORK}/repo" ""

# submodule と同じく gitdir が相対パスで書かれた .git ファイル
mkdir -p "${WORK}/rel/work"
git_q init -b relbranch "${WORK}/rel/real"
mv "${WORK}/rel/real/.git" "${WORK}/rel/real.git"
printf 'gitdir: ../real.git\n' >"${WORK}/rel/work/.git"
expect "相対パスの gitdir" "${WORK}/rel/work" "[relbranch]"

# CRLF で書かれた HEAD
mkdir -p "${WORK}/crlf/.git"
printf 'ref: refs/heads/crlf\r\n' >"${WORK}/crlf/.git/HEAD"
expect "CRLF の HEAD" "${WORK}/crlf" "[crlf]"

# ブランチ名の $(...) をプロンプト表示で実行しない
mkdir -p "${WORK}/inject/.git"
printf 'ref: refs/heads/$(touch %s/pwned)\n' "${WORK}" >"${WORK}/inject/.git/HEAD"
rendered="$(cd "${WORK}/inject" && _bdot_build_ps1 && printf '%s' "${PS1@P}")"
if [[ -e "${WORK}/pwned" || "${rendered}" != *'$(touch '* ]]; then
  printf 'FAIL ブランチ名の $(...) がプロンプトで実行された\n'
  fail_count=$((fail_count + 1))
fi

if ((fail_count > 0)); then
  exit 1
fi
printf 'OK prompt_test\n'
