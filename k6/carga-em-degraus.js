// Teste de carga em degraus: procura o ponto em que o servidor deixa de
// atender dentro dos limites (p95 < 500 ms e menos de 1% de falhas).
// Roda pelo botao do fluxo "Teste de carga". Nao faz parte do CD.
// O teste do CD (k6/fumaca.js) e um teste de fumaca, com carga leve.
//
// Cada degrau manda um numero FIXO de requisicoes por segundo durante 1 min.
// Se o servidor fica lento, o k6 continua mandando no mesmo ritmo,
// a fila cresce, e o ponto de quebra aparece no resultado.
import http from 'k6/http';
import { check } from 'k6';

const HOST = __ENV.HOST;
const URL = `http://${HOST}:8080/users`;

// O GET /users devolve todos os usuarios. Com o banco vazio, a resposta e "[]".
// O setup cria usuarios ate chegar a este numero, para o GET ler dados de verdade.
// 20 usuarios = resposta de ~3,8 KB. Ate 3200 req/s (~96 Mbit/s), a rede fica
// abaixo da rede base da t3.small (128 Mbit/s). A 6400 req/s (~190 Mbit/s),
// a instancia usa a folga de rede (burst), que dura alguns minutos.
const USUARIOS = 20;

// Cada degrau dobra o anterior, ate passar do limite do servidor.
const TAXAS = [50, 100, 200, 400, 800, 1600, 3200, 6400];

// Um degrau = um cenario do k6, com taxa constante e uma etiqueta propria.
// A etiqueta separa o resultado de cada degrau no resumo do k6.
function degrau(taxa, ordem) {
  return {
    executor: 'constant-arrival-rate',
    rate: taxa,
    timeUnit: '1s',
    duration: '1m',
    // Um degrau comeca 1 min depois do anterior.
    startTime: `${ordem}m`,
    // Usuarios virtuais criados antes do degrau. Criar no meio do degrau
    // atrasa o envio. Os degraus altos precisam de mais.
    preAllocatedVUs: Math.max(50, taxa / 8),
    // Limite de usuarios virtuais esperando resposta ao mesmo tempo.
    // Se faltar usuario virtual, o k6 descarta a requisicao e conta
    // em "dropped_iterations": outro sinal de que o servidor nao acompanha.
    maxVUs: 2000,
    tags: { degrau: String(taxa) },
  };
}

const scenarios = {};
const thresholds = {};
TAXAS.forEach((taxa, ordem) => {
  scenarios[`degrau_${taxa}`] = degrau(taxa, ordem);
  // Mesmos limites do CD, avaliados em cada degrau.
  thresholds[`http_req_duration{degrau:${taxa}}`] = ['p(95)<500'];
  thresholds[`http_req_failed{degrau:${taxa}}`] = ['rate<0.01'];
  // Requisicoes que o k6 nao mandou por falta de VU livre: o servidor nao
  // acompanhou o ritmo. Limite de 1% das requisicoes do degrau, como as falhas.
  thresholds[`dropped_iterations{scenario:degrau_${taxa}}`] = [`count<${(taxa * 60) / 100}`];
});

export const options = {
  scenarios,
  thresholds,
  // Mostra tambem a mediana e o p90 no resumo.
  summaryTrendStats: ['avg', 'min', 'med', 'max', 'p(90)', 'p(95)', 'p(99)'],
};

export function setup() {
  const existentes = http.get(URL).json().length;
  // Documento e email sao unicos no banco. O horario evita repetir valores.
  const execucao = Date.now();
  for (let i = existentes; i < USUARIOS; i++) {
    http.post(
      URL,
      JSON.stringify({
        firstName: 'Carga',
        lastName: `Usuario ${i}`,
        document: `${execucao}${i}`,
        balance: 100,
        email: `carga-${execucao}-${i}@exemplo.com`,
        password: 'teste',
        userType: 'COMMON',
      }),
      { headers: { 'Content-Type': 'application/json' } },
    );
  }
  const total = http.get(URL).json().length;
  console.log(`Usuarios no banco antes da carga: ${total}`);
}

export default function () {
  const resposta = http.get(URL);
  check(resposta, { 'status 200': (r) => r.status === 200 });
}
