#!/usr/bin/env bash
# Instala o atualizador na VM (rodar com sudo, na pasta deploy/vm). Precisa do gcloud e de acesso de leitura da conta
# da VM ao repositório us-east1-docker.pkg.dev/nomine-group/whatsapp-api.
set -euo pipefail
cd "$(dirname "$0")"
install -m 0755 whatsapp-api-update.sh /usr/local/bin/whatsapp-api-update
install -m 0644 whatsapp-api-update.service whatsapp-api-update.timer /etc/systemd/system/
gcloud auth configure-docker us-east1-docker.pkg.dev --quiet >/dev/null 2>&1
systemctl daemon-reload
systemctl enable --now whatsapp-api-update.timer
systemctl list-timers whatsapp-api-update.timer --no-pager
