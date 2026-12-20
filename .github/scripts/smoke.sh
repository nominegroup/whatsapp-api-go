#!/usr/bin/env bash
# Sobe a imagem com um Postgres descartável e espera o /health responder. Uso: smoke.sh <imagem>
set -euo pipefail
IMAGE="$1"
NET=smoke-$$
cleanup() {
  docker logs smoke-api 2>&1 | tail -40 || true
  docker rm -f smoke-api smoke-pg >/dev/null 2>&1 || true
  docker network rm "$NET" >/dev/null 2>&1 || true
}
trap cleanup EXIT
docker network create "$NET" >/dev/null
docker run -d --name smoke-pg --network "$NET" -e POSTGRES_PASSWORD=smoke -e POSTGRES_DB=whatsapp postgres:16-alpine >/dev/null
for _ in $(seq 1 30); do docker exec smoke-pg pg_isready -U postgres -d whatsapp >/dev/null 2>&1 && break; sleep 1; done
docker run -d --name smoke-api --network "$NET" -p 18084:8084 \
  -e DATABASE_URL="postgres://postgres:smoke@smoke-pg:5432/whatsapp?sslmode=disable" \
  -e AUTHENTICATION_JWT_SECRET="smoke-$RANDOM-$RANDOM" \
  -e AUTHENTICATION_GLOBAL_AUTH_TOKEN="smoke-$RANDOM-$RANDOM" \
  "$IMAGE" >/dev/null
for _ in $(seq 1 60); do
  if curl -fsS http://127.0.0.1:18084/health >/dev/null 2>&1; then echo "health ok"; exit 0; fi
  if [ "$(docker inspect -f '{{.State.Running}}' smoke-api)" != "true" ]; then echo "o container parou" >&2; exit 1; fi
  sleep 2
done
echo "o /health não respondeu em 120 s" >&2
exit 1
