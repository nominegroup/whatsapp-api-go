#!/usr/bin/env bash
# Troca o codechat_api pela imagem :stable quando ela muda (a CI move a tag depois da aprovação). Fixa o digest no
# docker-compose.override.yml, recria só o codechat_api (o Postgres fica) e espera o healthcheck; se não ficar
# saudável, volta para a imagem anterior. Roda pelo whatsapp-api-update.timer. Log: journalctl -t whatsapp-api-update
set -euo pipefail

REPO="${REPO:-us-east1-docker.pkg.dev/nomine-group/whatsapp-api/whatsapp-go-api}"
DIR="${DIR:-/opt/whatsapp-api}"
SERVICE=codechat_api
OVERRIDE="$DIR/docker-compose.override.yml"
STATE=/var/lib/whatsapp-api-update
HEALTH_TIMEOUT=180

log() { logger -t whatsapp-api-update -- "$*"; echo "$*"; }

# Escreve a linha "image:" do serviço codechat_api no override (cria se não houver); não mexe nos outros serviços.
set_image() {
  python3 - "$OVERRIDE" "$1" <<'PY'
import re, sys
path, image = sys.argv[1], sys.argv[2]
lines = open(path).read().split("\n")
start = next(i for i, l in enumerate(lines) if re.match(r"^  codechat_api:\s*$", l))
end = next((i for i in range(start + 1, len(lines)) if re.match(r"^  \S", lines[i]) or re.match(r"^\S", lines[i])), len(lines))
for i in range(start + 1, end):
    if re.match(r"^    image:", lines[i]):
        lines[i] = f"    image: {image}"
        break
else:
    lines.insert(start + 1, f"    image: {image}")
open(path, "w").write("\n".join(lines))
PY
}

healthy() {
  for _ in $(seq 1 $((HEALTH_TIMEOUT / 5))); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' "$SERVICE" 2>/dev/null)" = healthy ] && return 0
    sleep 5
  done
  return 1
}

mkdir -p "$STATE"
exec 9>"$STATE/lock"
flock -n 9 || { log "outra atualização em andamento"; exit 0; }

docker pull -q "$REPO:stable" >/dev/null
target=$(docker image inspect "$REPO:stable" --format '{{index .RepoDigests 0}}')
current=$(docker inspect -f '{{.Config.Image}}' "$SERVICE")
if [ "$current" = "$target" ]; then
  exit 0
fi

log "trocando $SERVICE: $current -> $target"
cp "$OVERRIDE" "$STATE/override.prev"
echo "$current" > "$STATE/image.prev"
set_image "$target"
cd "$DIR"
docker compose up -d --no-deps "$SERVICE"
if healthy; then
  log "ok: $SERVICE saudável em $target"
  docker image prune -f --filter "until=720h" >/dev/null || true
  exit 0
fi

log "ERRO: $SERVICE não ficou saudável em $target; voltando para $current"
cp "$STATE/override.prev" "$OVERRIDE"
docker compose up -d --no-deps "$SERVICE"
healthy && log "voltou para $current" || log "ERRO: $SERVICE também não ficou saudável em $current"
exit 1
