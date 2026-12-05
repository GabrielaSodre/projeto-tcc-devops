# Roda na EC2, pelo SSM (deploy/ssm.sh). Confere se a aplicacao responde.
# O pedido vai para 127.0.0.1: o trafego nao sai da EC2.
# Spring Boot demora para subir. Tenta por 60s em vez de chutar um sleep.
for i in $(seq 1 12); do
  if curl -fsS http://127.0.0.1:8080/health; then
    echo
    echo "Aplicacao no ar."
    exit 0
  fi
  echo "Tentativa $i falhou. Esperando 5s..."
  sleep 5
done
echo "A aplicacao nao respondeu em 60s."
exit 1
