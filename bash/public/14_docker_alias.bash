#!/usr/bin/env bash

# 補完設定: dockerの補完を設定
alias d='docker'
alias dc='docker compose'
# NOTE: WSL環境ではDocker Desktop未起動時にdockerスタブが警告をstdoutに出力し
#       exit code 1 を返すため、終了コードで成否を判定する（失敗時はキャッシュを作らない）
if command -v docker &>/dev/null && _bdot_cache_init_script docker-completion docker completion bash; then
  # shellcheck source=/dev/null disable=SC2154
  source "${_bdot_cache_file}"
  complete -F __start_docker d dc
fi

dps() {
  # docker ps の出力を整形して表示する
  if [[ "$1" = "-t" ]]; then
    (echo "NAME|IMAGE|COMPOSE_FILE|SERVICE" && docker ps --format '{{.Names}}|{{.Image}}|{{.Label "com.docker.compose.project.config_files"}}|{{.Label "com.docker.compose.service"}}') | column -t -s '|'
  else
    docker ps -q | xargs docker inspect | jq -r '.[] | {
      name:         .Name[1:],
      image:        .Config.Image,
      compose_file: (.Config.Labels["com.docker.compose.project.config_files"] // "-"),
      service:      (.Config.Labels["com.docker.compose.service"] // "-")
    }'
  fi
}
