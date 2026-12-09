# Incidentes e detecção de anomalias

```mermaid
flowchart TD
  A[New Relic detecta anomalia ou Prometheus alerta] --> B[PagerDuty abre incidente e Discord notifica]
  B --> C[Responsável reconhece, usa dashboards e correlaciona o trace]
  C --> D[Classifica impacto e executa o procedimento de mitigação]
  D --> E[Sonda confirma recuperação e responsável comunica as ONGs]
  E --> F[Encerra, mede MTTR e publica pós-incidente sem culpabilização]
  F --> G[Registra ações preventivas com responsáveis e prazos]
```

Use política de alerta SolidaryTech no New Relic com uma condição NRQL de anomalia para a latência do serviço de doações. A consulta sugerida parte dos spans de servidor identificados pelo OpenTelemetry. Primeiro valide o nome dos atributos no evento real.

```sql
FROM Span SELECT percentile(duration.ms, 95)
WHERE service.name = 'donation-service'
  AND (http.request.method = 'POST' OR http.method = 'POST')
  AND (url.path = '/donations' OR http.target = '/donations')
```

A condição usa o limite superior, três desvios-padrão por cinco minutos, janela de um minuto, Event flow e atraso de dois minutos. Gere tráfego regular e aguarde a primeira série no histórico do sinal. Depois injete latência controlada com `tests/traffic.py --mode slow` e compare o p95 observado com a faixa esperada. Consulte Issues & Activity para verificar se o modelo abriu um evento. Uma janela de ensaio valida a configuração e a recepção do sinal. A formação de uma linha de base estável depende de tráfego representativo ao longo do tempo. O alerta de queima do orçamento do Prometheus permanece como complemento. [Detecção de anomalias no New Relic](https://docs.newrelic.com/docs/alerts/create-alert/set-thresholds/anomaly-detection/)

Um incidente de doações recebe prioridade alta quando o sucesso sai da meta e o impacto é confirmado pela sonda. Registre o horário de detecção, responsável, sintomas, alterações tentadas e evidência de recuperação. O runbook da operação regional está no [PCN](PCN.md).

O comando `python3 scripts/newrelic.py --trace-id TRACE --configure` valida o trace e a amostra antes de criar a condição por NerdGraph. Defina a chave de usuário e o ID da conta fora do Git. [NerdGraph](https://docs.newrelic.com/docs/apis/nerdgraph/examples/nerdgraph-api-nrql-condition-alerts/)
