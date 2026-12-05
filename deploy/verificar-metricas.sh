# Roda na EC2, pelo SSM (deploy/ssm.sh). Pergunta ao Prometheus se a versao nova
# ficou dentro dos limites durante o k6.
# Recebe do CD: INICIO_K6 (hora de inicio do k6, em segundos).
#
# Mesmas consultas do painel da Grafana. Muda so a janela:
# do inicio do k6 ate agora, em vez de $__rate_interval.
set -e

# Espera duas coletas (5s cada) para o Prometheus ver o fim do k6.
sleep 10
JANELA="$(( $(date +%s) - INICIO_K6 ))s"
echo "Janela da consulta: $JANELA"

# Pergunta ao Prometheus e devolve so o numero da resposta.
consultar() {
  curl -s -G http://127.0.0.1:9090/api/v1/query \
    --data-urlencode "query=$1" \
    | jq -r '.data.result[0].value[1] // "vazio"'
}

ERRO="(sum(rate(http_server_requests_seconds_count{job='projetotcc', status=~'5..'}[$JANELA])) or vector(0)) / sum(rate(http_server_requests_seconds_count{job='projetotcc'}[$JANELA]))"
P95="histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket{job='projetotcc'}[$JANELA])))"

echo "Taxa de erro 5xx: $(consultar "$ERRO") (limite: 0.01)"
echo "Latencia p95: $(consultar "$P95") s (limite: 0.5)"

# "< bool" faz o Prometheus comparar: 1 = passou, 0 = falhou.
# Sem trafego a conta da NaN, e o "bool" devolve 0.
# So "1" mantem a versao. Qualquer outra resposta faz rollback.
ERRO_OK=$(consultar "$ERRO < bool 0.01")
P95_OK=$(consultar "$P95 < bool 0.5")

if [ "$ERRO_OK" != "1" ] || [ "$P95_OK" != "1" ]; then
  echo "Metricas fora do limite ou sem dados. Vai fazer rollback."
  exit 1
fi
echo "Metricas dentro do limite. A versao fica no ar."
