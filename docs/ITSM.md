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

Selecione desvio de limite superior e janela de agregação de um minuto. Gere tráfego regular e aguarde a formação da linha de base. Depois injete latência controlada em uma janela de demonstração e salve o gráfico com a faixa de comportamento esperado e o evento emitido. O alerta de queima do orçamento do Prometheus permanece como complemento.

Um incidente de doações recebe prioridade alta quando o sucesso sai da meta e o impacto é confirmado pela sonda. Registre o horário de detecção, responsável, sintomas, alterações tentadas e evidência de recuperação. O runbook da operação regional está no [PCN](PCN.md).

O comando `python3 scripts/newrelic.py --trace-id TRACE --policy-id ID` valida o trace e a amostra antes de criar a condição por NerdGraph. Defina a chave de usuário e o ID da conta fora do Git. [NerdGraph](https://docs.newrelic.com/docs/apis/nerdgraph/examples/nerdgraph-api-nrql-condition-alerts/)
