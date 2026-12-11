#!/usr/bin/env bash

# gh の OAuth トークンは広い権限を持つため、シェル全体には export せず、必要なコマンドにだけ渡す。
# 未認証 GitHub API のレート制限 (60 req/h) を避けたい場面で使う。
# 例: `mise install` の attestation 検証が共有 IP 配下で 403 になるとき → `ghtoken mise install`
# トークンは実行のたびに gh から取得するので、シェル起動時のコストはかからない。
ghtoken() {
  local token
  token="$(gh auth token 2>/dev/null)"
  if [[ -n "${token}" ]]; then
    GITHUB_TOKEN="${token}" "$@"
  else
    "$@"
  fi
}
