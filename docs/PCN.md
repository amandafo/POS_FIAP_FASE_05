# Plano de Continuidade de Negócios

A prioridade é restaurar o recebimento de doações. A API pode aceitar novas doações quando o PostgreSQL gravável estiver disponível. O publicador reenvia eventos que ficaram pendentes. O pagamento do hackathon é simulado.

| Indicador | Meta do exercício | Medição |
| --- | --- | --- |
| RTO para doações | 30 minutos | Primeiro HTTP 201 válido na região secundária, contado a partir do início documentado da falha. |
| RPO para doações | 5 minutos | Verificação das doações confirmadas antes da falha. Se houver perda, medir a distância entre a falha e o último ponto recuperável. |
| Integridade | Uma doação por chave | Repetir uma chave gravada antes do failover e conferir o ID retornado. |

O EKS principal em us-east-1 opera com RDS PostgreSQL criptografado. O espelho em us-west-2 tem VPC, EKS, PostgreSQL e fila próprios, com capacidade reduzida. O DynamoDB de voluntários replica entre as regiões. Os serviços de aplicação do standby permanecem com zero réplicas até o failover.

O AWS Academy negou `rds:CreateDBInstanceReadReplica`. Neste perfil o standby usa backups lógicos PostgreSQL criptografados em um bucket S3 da segunda região. Um checkpoint contém os dois bancos, identifica os arquivos por hash SHA-256 e publica o manifesto somente quando ambos os arquivos estão íntegros. O comando `bash scripts/aws/backup.sh --watch` agenda checkpoints a cada três minutos durante a janela. O caminho de réplica nativa permanece disponível por `TF_VAR_dr_method=replica` nas contas com permissões para criá-la.

## Ensaio

1. Suba o standby com `make aws-dr-up`, rode `make aws-standby-platform aws-standby-init` e publique os digests no standby via `bash scripts/aws/deliver.sh standby`.
2. Use `python3 tests/dr.py --checkpoint --ngo-id ID --report /caminho/externo/dr.json`. O teste confirma doações no primário, salva um checkpoint e simula a indisponibilidade com a desativação dos workloads principais via Argo CD.
3. O script restaura e verifica a integridade do checkpoint no PostgreSQL secundário, ativa seus serviços via GitOps, registra uma nova doação e confirma o evento na fila regional. Recolha IDs ausentes e horários. Compare o RTO e o RPO medidos com as metas.
4. Abra o fluxo de incidente de acordo com a prioridade e comunique o resultado. Após uma falha real, mantenha o acesso de escrita da região antiga isolado até reconciliar dados e eventos a partir da região que assumiu. Realize a volta em uma janela aprovada.

O SQS é regional. A recuperação preserva os registros do outbox que estavam pendentes no checkpoint. Eventos fora desse ponto precisam de reconciliação. Uma fila Standard pode entregar a mesma mensagem mais de uma vez. Consumidores usam o ID estável do evento para deduplicação.

## Resultado do corte de teste

Na janela de 9 de dezembro de 2026, o standby confirmou a primeira nova doação em **96,48 segundos**. As três doações de referência foram recuperadas sem perda na amostra, com RPO observado de **0 segundo**. A repetição de cada chave de idempotência retornou o ID já registrado. O evento da nova doação foi recebido na fila de us-west-2.

Esse resultado usa um checkpoint controlado e uma amostra de dados fictícios. O RPO de operação continua sujeito ao intervalo, à duração e ao sucesso do último checkpoint.

Em uma indisponibilidade regional em que o Kubernetes primário não responde, isole o ingresso de escrita da região antiga pelo controle de tráfego externo. Com esse isolamento confirmado, execute `bash scripts/aws/failover.sh --primary-isolated`. O comando usa as credenciais verificadas na região secundária, o manifesto do checkpoint no S3 secundário e os Secrets instalados previamente no standby.
