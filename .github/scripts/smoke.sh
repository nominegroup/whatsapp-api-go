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
# Mesma configuração da VM (fora os segredos): várias variáveis não têm padrão no código, só no docker-compose.yml.
ENV_FILE=$(mktemp)
cat > "$ENV_FILE" <<ENV
DATABASE_URL=postgres://postgres:smoke@smoke-pg:5432/whatsapp?sslmode=disable
AUTHENTICATION_JWT_SECRET=smoke-$RANDOM-$RANDOM
AUTHENTICATION_GLOBAL_AUTH_TOKEN=smoke-$RANDOM-$RANDOM
AUTHENTICATION_JWT_EXPIRES_IN=3600
LOG_LEVEL=info
DATABASE_SAVE_DATA_NEW_MESSAGE=true
DATABASE_SAVE_MESSAGE_UPDATE=false
DATABASE_SAVE_DATA_CONTACTS=false
WEBHOOK_GLOBAL_ENABLED=false
QRCODE_LIMIT=5
QRCODE_EXPIRATION_TIME=30
QRCODE_LIGHT_COLOR=#ffffff
QRCODE_DARK_COLOR=#198754
CONFIG_SESSION_PHONE_CLIENT=DESKTOP
CONFIG_SESSION_PHONE_NAME=CodeChat
WHATSAPP_PAIRING_TIMEOUT=3m
WHATSAPP_AUTO_RECONNECT=true
WHATSAPP_STARTUP_RECONNECT_CONCURRENCY=5
WHATSAPP_CONNECT_TIMEOUT=30
WHATSAPP_RECONNECT_INITIAL_DELAY=2
WHATSAPP_RECONNECT_MAX_DELAY=60
WHATSAPP_PROFILE_PICTURE_TIMEOUT=15
WHATSAPP_ADDRESS_CACHE_TTL=168h
MESSAGE_PROCESSING_WORKERS=4
MESSAGE_PROCESSING_QUEUE_SIZE=100
MESSAGE_PROCESSING_TIMEOUT=60s
MESSAGE_GROUP_INFO_TIMEOUT=30s
MESSAGE_SEND_TIMEOUT=30s
ENV
docker run -d --name smoke-api --network "$NET" -p 18084:8084 --env-file "$ENV_FILE" "$IMAGE" >/dev/null
for _ in $(seq 1 60); do
  if curl -fsS http://127.0.0.1:18084/health >/dev/null 2>&1; then echo "health ok"; exit 0; fi
  if [ "$(docker inspect -f '{{.State.Running}}' smoke-api)" != "true" ]; then echo "o container parou" >&2; exit 1; fi
  sleep 2
done
echo "o /health não respondeu em 120 s" >&2
exit 1
