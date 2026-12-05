# Roda na EC2, pelo SSM (deploy/ssm.sh). Volta para a versao que estava no ar
# antes do deploy (arquivo gravado por deploy/subir-versao.sh).
# Recebe do CD: CONTAINER e SIMULAR_FALHA.
set -e

ARQUIVO_ANTERIOR=/home/ec2-user/versao-anterior

ANTERIOR=$(cat "$ARQUIVO_ANTERIOR")
if [ -z "$ANTERIOR" ]; then
  echo "Nao existe versao anterior. Nada para voltar."
  exit 1
fi
NO_AR=$(docker inspect -f '{{.Config.Image}}' "$CONTAINER" || true)
if [ "$NO_AR" = "$ANTERIOR" ] && [ "$SIMULAR_FALHA" != "true" ]; then
  echo "Versao ja instalada"
  exit 0
fi
echo "Voltando para $ANTERIOR"
docker rm -f "$CONTAINER" || true
docker run -d \
  --name "$CONTAINER" \
  --restart unless-stopped \
  --network monitoramento \
  -p 8080:8080 \
  -e APP_HEALTH_FAIL=false \
  "$ANTERIOR"
