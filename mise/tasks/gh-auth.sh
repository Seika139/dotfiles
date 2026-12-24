#!/usr/bin/env bash

#MISE description="GitHub の認証を管理する"
#MISE quiet=true
#MISE interactive=true
#USAGE arg "[subcommand]" help="実行するサブコマンド" {
#USAGE   choices "status" "verify-token"
#USAGE }

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

# shellcheck source=mise/tasks/common.sh
# shellcheck disable=SC1091
source "${ROOT_DIR}/mise/tasks/common.sh"

SUBCOMMANDS=(
  $'status\tGitHub 認証の状態を確認する'
  $'verify-token\tGitHub トークンを検証する'
)

subcommand=$(subcommand_or_fail "${usage_subcommand:-}" "${SUBCOMMANDS[@]}") || exit 1

# HTTP ステータスの意味を表示する。200 以外は非ゼロを返す。
explain_status() {
  case "$1" in
  200)
    print_green "[OK] 200: リポジトリの内容を読み取れます"$'\n'
    echo "公開リポジトリは権限のないトークンでも 200 になり得るため、権限の確認には非公開リポジトリを使ってください。"
    return 0
    ;;
  301) print_yellow "[NG] 301: リポジトリが改名または移動されています"$'\n' ;;
  401) print_red "[NG] 401: トークンが無効です（貼り間違い・期限切れ・失効）"$'\n' ;;
  403) print_red "[NG] 403: アクセスを拒否されました（SAML SSO 未承認・org のポリシー・権限不足・レート制限）"$'\n' ;;
  404) print_red "[NG] 404: リポジトリが見えません（トークンの対象外・権限不足・空のリポジトリ）"$'\n' ;;
  429) print_yellow "[NG] 429: レート制限中です。時間を置いて再実行してください"$'\n' ;;
  5??) print_yellow "[NG] $1: GitHub 側のエラーです。時間を置いて再実行してください"$'\n' ;;
  000) print_red "[NG] 000: 応答がありません（DNS・プロキシ・TLS などの接続エラー）"$'\n' ;;
  *) print_red "[NG] $1: 想定外のステータスです"$'\n' ;;
  esac
  return 1
}

verify_token() {
  local line host api_url token_source token repo response status scopes
  local hosts=()

  # shellcheck disable=SC2016
  while IFS= read -r line; do
    hosts+=("$line")
  done < <(gh auth status --json hosts \
    --jq '.hosts | to_entries[] | .key as $host | .value[] | select(.active) | "\($host)\t\(.login)"')

  # API の URL とリポジトリ一覧がホストごとに異なるため、最初にホストを選ぶ
  host=$(select_one --prompt "ホスト > " -- ${hosts[@]+"${hosts[@]}"}) || return 1
  case "$host" in
  github.com) api_url="https://api.github.com" ;;
  *) api_url="https://${host}/api/v3" ;;
  esac

  # 取得に時間がかかるため、トークンを選ぶ間に裏で進めておく。
  # 検証対象のトークンで取得すると権限のないリポジトリが候補に出ないので、gh のログインを使う。
  exec 3< <(gh api --hostname "$host" --paginate 'user/repos?per_page=100' --jq '.[].full_name' </dev/null)

  token_source=$(select_one --prompt "トークン > " -- \
    $'保存済み\tgh に保存されている、選択したホストのトークンを使う' \
    $'貼り付け\t検証するトークンを入力する') || return 1

  if [[ "$token_source" == "保存済み" ]]; then
    token=$(gh auth token --hostname "$host") || return 1
  else
    read -rsp "token: " token
    echo
  fi
  if [[ -z "$token" ]]; then
    print_red "[Error] トークンが空です"$'\n' >&2
    return 1
  fi

  repo=$(fzf --prompt "リポジトリ > " <&3) || return 1
  exec 3<&-

  # トークンがプロセス一覧に出ないよう、ヘッダーは引数ではなく stdin で渡す。
  # 接続エラー時も curl は 000 を出力するので、終了コードは無視して説明に進む。
  response=$(printf 'Authorization: Bearer %s\n' "$token" |
    curl -sS -o /dev/null -w '%{http_code}\t%header{x-oauth-scopes}' -H @- \
      "${api_url}/repos/${repo}/contents/") || true
  IFS=$'\t' read -r status scopes <<<"$response"

  printf '%s/%s\n' "$host" "$repo"
  explain_status "$status" || return 1

  # スコープの一覧を返すのは classic PAT と OAuth トークンだけ
  case "$token" in
  github_pat_* | ghu_* | ghs_*)
    print_orange "[権限の範囲] "
    echo "この種類のトークンは API で権限の一覧を取得できません。GitHub の設定画面で確認してください。"
    ;;
  *)
    print_cyan "[権限の範囲] "
    echo "${scopes:-なし}"
    ;;
  esac
}

main() {
  case "$subcommand" in
  status)
    gh auth status
    ;;
  verify-token)
    verify_token
    ;;
  *)
    print_red "[Error] Unknown Subcommand '$subcommand'"$'\n' >&2
    exit 1
    ;;
  esac
}

main
