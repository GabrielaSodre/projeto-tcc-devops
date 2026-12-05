#!/usr/bin/env bash
# Roda um script na EC2 pelo AWS SSM (Run Command) e mostra a saida.
# Substitui o SSH: a porta 22 da EC2 fica fechada.
#
# Uso: bash deploy/ssm.sh <script> [NOME ...]
#   <script>  arquivo que vai rodar na EC2 (como root)
#   NOME      variaveis do runner que o script precisa (ex.: VERSAO)
#
# Precisa de: EC2_INSTANCE_ID e credenciais da AWS (passo "Entrar na AWS").
set -euo pipefail

SCRIPT="$1"
shift

# O SSM nao leva as variaveis do runner para a EC2.
# Cada uma vira uma linha "export NOME=valor" no comeco do script.
# "${!NOME}" e o valor da variavel cujo nome esta em NOME.
# O "%q" protege o valor: o shell da EC2 le como texto, nunca como comando.
CONTEUDO="#!/bin/bash"$'\n'
for NOME in "$@"; do
  CONTEUDO+="export $NOME=$(printf '%q' "${!NOME}")"$'\n'
done
CONTEUDO+="$(cat "$SCRIPT")"

# O SSM recebe o script como texto, dentro de um JSON.
# executionTimeout: o SSM mata o script na EC2 depois de 300 s.
PARAMETROS=$(mktemp)
jq -n --arg comando "$CONTEUDO" \
  '{commands: [$comando], executionTimeout: ["300"]}' > "$PARAMETROS"

# --timeout-seconds: se a EC2 nao pegar o comando em 60 s, o SSM desiste.
ID=$(aws ssm send-command \
  --instance-ids "$EC2_INSTANCE_ID" \
  --document-name AWS-RunShellScript \
  --comment "CD: $SCRIPT" \
  --timeout-seconds 60 \
  --parameters "file://$PARAMETROS" \
  --query Command.CommandId \
  --output text)
echo "Comando $ID enviado para a EC2. Esperando terminar..."

# Pergunta o estado a cada 5 s, por no maximo 10 min.
# Logo depois do envio, o SSM ainda pode responder "InvocationDoesNotExist".
for i in $(seq 1 120); do
  sleep 5
  STATUS=$(aws ssm get-command-invocation \
    --command-id "$ID" \
    --instance-id "$EC2_INSTANCE_ID" \
    --query Status \
    --output text 2>&1) || true
  case "$STATUS" in
    Pending | InProgress | Delayed | *InvocationDoesNotExist*) continue ;;
  esac
  break
done

# Mostra o que o script escreveu na EC2.
RESULTADO=$(aws ssm get-command-invocation \
  --command-id "$ID" \
  --instance-id "$EC2_INSTANCE_ID" \
  --output json) || true
echo "$RESULTADO" | jq -r '.StandardOutputContent // empty'
echo "$RESULTADO" | jq -r '.StandardErrorContent // empty' >&2

echo "Estado final na EC2: $STATUS"
[ "$STATUS" = "Success" ]
