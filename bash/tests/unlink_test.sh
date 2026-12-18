#!/usr/bin/env bash
# mise.toml の [dotfiles] が作るシンボリックリンクを unlink.sh がすべて削除できるかを確認する。
# リンクの作成側 (mise.toml) と削除側 (unlink.sh) のずれを検出するためのテスト。
#
# 実行: bash bash/tests/unlink_test.sh

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${TEST_DIR}/../.." && pwd)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${TEST_HOME}"' EXIT

# `[dotfiles]` の `"~/<target>" = { source = "<source>", mode = "symlink" }` を読み取る。
mapfile -t entries < <(
  sed -nE 's|^"~/([^"]+)" = \{ source = "([^"]+)", mode = "symlink".*|\1\t\2|p' "${REPO_ROOT}/mise.toml"
)
if ((${#entries[@]} == 0)); then
  printf 'FAIL mise.toml から symlink 定義を読み取れませんでした\n'
  exit 1
fi

for entry in "${entries[@]}"; do
  target="${entry%%$'\t'*}"
  source_rel="${entry#*$'\t'}"
  mkdir -p "$(dirname "${TEST_HOME}/${target}")"
  ln -s "${REPO_ROOT}/${source_rel}" "${TEST_HOME}/${target}"
done

# Windows の Git Bash は既定で ln -s がコピーになるため、リンクを作れない環境ではスキップする。
if [[ ! -L "${TEST_HOME}/${entries[0]%%$'\t'*}" ]]; then
  printf '%s\n' "SKIP: この環境ではシンボリックリンクを作成できません"
  exit 0
fi

# パスに dotfiles を含んでいても、このリポジトリの外を指すリンクは削除しない
OTHER_DIR="$(mktemp -d)"
trap 'rm -rf "${TEST_HOME}" "${OTHER_DIR}"' EXIT
mkdir -p "${OTHER_DIR}/dotfiles"
touch "${OTHER_DIR}/dotfiles/gitconfig"
ln -s "${OTHER_DIR}/dotfiles/gitconfig" "${TEST_HOME}/.gitconfig"

HOME="${TEST_HOME}" bash "${REPO_ROOT}/unlink.sh" <<<"y" >/dev/null

fail_count=0
if [[ -L "${TEST_HOME}/.gitconfig" ]]; then
  printf 'ok リポジトリの外を指す ~/.gitconfig は残っている\n'
else
  printf 'FAIL unlink.sh がリポジトリの外を指す ~/.gitconfig を削除しました\n'
  fail_count=$((fail_count + 1))
fi
for entry in "${entries[@]}"; do
  target="${entry%%$'\t'*}"
  if [[ -L "${TEST_HOME}/${target}" ]]; then
    printf 'FAIL unlink.sh が ~/%s を削除しませんでした\n' "${target}"
    fail_count=$((fail_count + 1))
  else
    printf 'ok ~/%s\n' "${target}"
  fi
done

printf 'Passed: %d, failed: %d\n' "$((${#entries[@]} + 1 - fail_count))" "${fail_count}"
[[ "${fail_count}" -eq 0 ]]
