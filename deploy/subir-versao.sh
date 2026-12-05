# Roda na EC2, pelo SSM (deploy/ssm.sh). Troca o conteiner pela versao nova.
# Recebe do CD: IMAGE, VERSAO, CONTAINER, FORCAR e SIMULAR_FALHA.
#
# O pull vem ANTES do rm de proposito.
# Se a versao nao existir no ghcr.io, o pull falha, o "set -e" para o script
# e a versao antiga continua no ar.
set -e

# Guarda a versao no ar. O rollback le este arquivo.
ARQUIVO_ANTERIOR=/home/ec2-user/versao-anterior

docker inspect -f '{{.Config.Image}}' "$CONTAINER" > "$ARQUIVO_ANTERIOR" || true
NO_AR=$(cat "$ARQUIVO_ANTERIOR")
if [ "$NO_AR" = "$IMAGE:$VERSAO" ] && [ "$FORCAR" != "true" ] && [ "$SIMULAR_FALHA" != "true" ]; then
  echo "A versao $VERSAO ja esta no ar. Nada a fazer."
  exit 0
fi
docker network inspect monitoramento >/dev/null 2>&1 || docker network create monitoramento
docker pull "$IMAGE:$VERSAO"
docker rm -f "$CONTAINER" || true
docker run -d \
  --name "$CONTAINER" \
  --restart unless-stopped \
  --network monitoramento \
  -p 8080:8080 \
  -e APP_HEALTH_FAIL="$SIMULAR_FALHA" \
  "$IMAGE:$VERSAO"
