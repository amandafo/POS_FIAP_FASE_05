# Validação da entrega

## APIs, persistência e fila

Com a aplicação principal sincronizada no Argo CD, abra os túneis com `make aws-open`. Grave o resultado fora do repositório.

```bash
evidencias="$PWD/../evidencias_fase_05"
mkdir -p "$evidencias"
python3 tests/e2e.py \
  --ngo http://127.0.0.1:38081 \
  --donation http://127.0.0.1:38082 \
  --volunteer http://127.0.0.1:38083 >"$evidencias/aws-e2e-primary.json"
bash tests/cloud-queue.sh primary "$evidencias/aws-e2e-primary.json"
```

O teste confirma os três serviços, a unicidade da doação, a rejeição de uma chave reutilizada com outro valor e a publicação do evento. O teste `bash tests/queue-outage.sh` valida a retomada da fila local.

## Confiabilidade e recuperação regional

Use `tests/traffic.py` para gerar carga e `tests/metrics.py` para consultar os dois SLIs e o p95 de uso dos três pods. Os modos de falha exigem o token do ensaio. Depois, execute `tests/incident.py` para registrar Firing, recuperação HTTP e resolução. O requisito de detecção comportamental depende da condição de baseline no New Relic descrita no [guia ITSM](ITSM.md).

A sequência de backup e failover está no [Plano de Continuidade](PCN.md). Rode o corte somente em uma janela reservada. Ele desativa as escritas no primário durante o exercício.

## Fechamento de janela

`make aws-down` revisa o escopo e desmonta os recursos da SolidaryTech nas duas regiões. Capture os resultados antes de executar, porque as bases do ensaio são removidas. O bucket dos checkpoints retém os arquivos por até sete dias. O bucket versionado de estado permanece disponível para a próxima execução.

## Registro da entrega

Durante a janela, salve no diretório externo o inventário da AWS CLI, os planos e resultados do Terraform, o estado de sincronização no Argo CD e a saída integral dos testes. Registre as telas de Grafana e do New Relic com a janela de tempo visível. Ao comprovar a recuperação, inclua o estado do standby, a integridade do checkpoint, os IDs recuperados e o evento da nova doação na fila da segunda região.

No PDF, inclua as capturas e os trechos da saída real com o comando de reprodução e o contexto do ensaio. Oculte credenciais, contas em URLs de infraestrutura e dados pessoais. Use os resultados registrados no laboratório e preserve as evidências intermediárias no diretório externo.
