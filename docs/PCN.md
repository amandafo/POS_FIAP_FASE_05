# Plano de Continuidade de Negócios

A prioridade é restaurar o recebimento de doações. A API pode aceitar novas doações quando o PostgreSQL gravável estiver disponível. O publicador reenvia eventos que ficaram pendentes. O pagamento do hackathon é simulado.

| Indicador | Meta do exercício | Medição |
| --- | --- | --- |
| RTO para doações | 30 minutos | Primeiro HTTP 201 válido na região secundária, contado a partir do início documentado da falha. |
| RPO para doações | 5 minutos | Verificação das doações confirmadas antes da falha. Se houver perda, medir a distância entre a falha e o último ponto recuperável. |
| Integridade | Uma doação por chave | Repetir uma chave gravada antes do failover e conferir o ID retornado. |

O EKS principal em us-east-1 opera com uma instância RDS PostgreSQL criptografada. O standby em us-west-2 tem rede, EKS, fila e réplica PostgreSQL. O DynamoDB de voluntários replica entre as regiões. As réplicas dos serviços do standby ficam zeradas até a promoção para evitar operações concorrentes. A aplicação registra o evento da doação na mesma transação do banco. O SQS é regional e os eventos usam IDs estáveis para reconciliação.

## Ativação e retorno

1. Declare o incidente e registre o último ID confirmado. No exercício, execute `tests/dr.py` para medir a janela. O comando desativa as réplicas principais via GitOps e aguarda a interrupção das escritas.
2. Promova a réplica RDS em us-west-2 e espere a AWS confirmar que ela está disponível para escrita. Ative a região secundária pelo Argo CD e direcione o cliente ao novo endpoint.
3. Confirme as doações anteriores, uma nova doação e a publicação na fila regional. Registre IDs, horários e itens ausentes. Compare com RTO e RPO e comunique os resultados.
4. Após uma falha real, mantenha a região antiga sem receber gravações. Recrie uma réplica a partir da região corrente, valide o atraso, reconcilie os eventos e faça a troca de volta em uma janela aprovada. Os dois lados precisam estar reconciliados antes de reabilitar a antiga região.

A promoção rompe a relação de replicação anterior. Monitore o atraso da réplica e o tempo de promoção durante o ensaio. Os valores do teste são amostras do laboratório e devem acompanhar a entrega.
