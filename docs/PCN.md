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
