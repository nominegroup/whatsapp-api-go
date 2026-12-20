# Fork da Nomine

Fork de [code-chat-br/whatsapp-api-go](https://github.com/code-chat-br/whatsapp-api-go), a API não oficial do
nominechat (modos não oficial e híbrido). Roda na VM `hub-tailscale-wa` (nomine-group, us-east1-b), atrás da rede
interna. O resto do repositório é o original: o que é da Nomine fica neste arquivo, em `.github/` (arquivos `nomine-*`
e `scripts/smoke.sh`) e em `deploy/vm/`, para o merge do upstream não conflitar.

Licença AGPL-3.0 (a do projeto): o fork é público, e o código que roda na VM é o deste repositório.

## Por que existe

O WhatsApp recusa clientes com versão velha: `Client outdated (405)` no log da VM, `client_outdated` no webhook e,
no painel, o QR Code não sai. A versão vem da biblioteca whatsmeow compilada na imagem. A imagem pública
`codechat/whatsapp-go-api` parou em 28/07/2026 e foi recusada em 19/12/2026. Aqui a imagem é nossa e a whatsmeow é
atualizada toda semana.

## Mudanças no código

Poucas e pequenas, para o merge do upstream continuar simples. Cada uma tem comentário `nomine fork` no código.

- `GET /instance/connect/{instance}` repetido durante o pareamento devolve o QR atual (`base64`, `code`, `count`) em
  vez de só `alreadyConnecting`. Sem isso, a tela do chat, que consulta a cada 5 s, ficava no primeiro QR e travava
  em "Gerando o QR Code…" quando ele vencia (`pairingInProgressResult` em `internal/whatsapp/service.go`).

## Esteira

| Workflow | Quando | O quê |
|---|---|---|
| `Imagem (Nomine)` (`nomine-image.yml`) | PR e push na `main` | `go vet` e `go test`, build da imagem, smoke (Postgres + `/health`). Na `main`: publica `us-east1-docker.pkg.dev/nomine-group/whatsapp-api/whatsapp-go-api:sha-<commit>` e espera aprovação no environment `production` para mover a tag `:stable` |
| `Whatsmeow (Nomine)` (`nomine-whatsmeow.yml`) | segunda, 09:00 (São Paulo) | Saiu whatsmeow nova: branch `bot/whatsmeow-<versão>` com a atualização e os testes, e uma issue com o resultado e o link do PR |
| `Upstream (Nomine)` (`nomine-upstream.yml`) | segunda, 08:00 (São Paulo) | Commit novo no code-chat-br: branch `bot/upstream-<commit>` com o merge e uma issue com o link do PR; conflito vira issue de merge manual |

A organização não deixa o Actions abrir PR, por isso os jobs semanais abrem issue com o link: uma pessoa abre o PR, que
roda a CI completa. A trava `TestWhatsmeowVersionForWebhookCoverage` do projeto exige revisar a matriz de eventos a
cada versão: o job atualiza a versão revisada e, se `TestWebhookEventCoverage` continuar passando (nenhum evento novo),
os testes passam; se quebrar, a issue pede revisão.

Acesso ao GCP: Workload Identity (`github-whatsapp-api-go`, só a `main` deste repositório) na conta
`whatsapp-api-ci@nomine-group`, que só escreve no repositório `whatsapp-api` do Artifact Registry. Sem chave.

## VM

`deploy/vm/install.sh` (uma vez, com `sudo`) instala `whatsapp-api-update` e o timer: às 04:00 a VM puxa `:stable`;
se o digest mudou, fixa o digest em `/opt/whatsapp-api/docker-compose.override.yml`, recria só o `codechat_api` (as
sessões ficam no Postgres e reconectam) e espera o healthcheck; se não ficar saudável, volta para a imagem anterior.

- Na hora: `sudo systemctl start whatsapp-api-update` (ou o script direto).
- Log: `journalctl -t whatsapp-api-update`.
- Voltar a uma imagem: `gcloud artifacts docker tags add <imagem>@<digest> <imagem>:stable` e rodar o atualizador.

## Urgência

Se o WhatsApp recusar a versão antes do job semanal, rodar `Whatsmeow (Nomine)` à mão (Actions → Run workflow), abrir
o PR, fazer o merge, aprovar o `promote` e rodar `sudo systemctl start whatsapp-api-update` na VM.
