# SolidaryTech · Hackathon FIAP Fase 5

SolidaryTech reúne as APIs de cadastro de ONGs, processamento de doações e cadastro de voluntários. A doação é registrada no PostgreSQL e seu evento é enviado ao SQS. O cenário acadêmico usa pagamentos e dados fictícios.

| Serviço | Tecnologia | Dados | Porta local |
| --- | --- | --- | --- |
| `ngo-service` | Python e Flask | PostgreSQL | 28081 |
| `donation-service` | Go | PostgreSQL e SQS | 28082 |
| `volunteer-service` | Python e Flask | DynamoDB | 28083 |

A criação de doações aceita `Idempotency-Key`. A primeira requisição registra a doação e o evento em uma transação. Repetir a chave com o mesmo conteúdo devolve a mesma doação, com `Idempotent-Replayed: true`. Alterar o conteúdo devolve HTTP 409. O evento pode ser reenviado pelo SQS e tem um ID para deduplicação.

## Desenvolvimento local

Execute com Docker, Compose, Python 3 e AWS CLI. O ambiente local usa PostgreSQL, ElasticMQ e DynamoDB Local.

```bash
docker compose up --build -d
python3 tests/e2e.py > /tmp/solidarytech-e2e.json
bash tests/local-queue.sh /tmp/solidarytech-e2e.json
(cd donation-service && go vet ./... && go test ./...)
docker compose down
```

## AWS Academy

O ambiente principal usa `us-east-1`. O standby em `us-west-2` tem versão do PostgreSQL replicada entre regiões e capacidade inicial reduzida no Kubernetes. Use uma conta de laboratório autorizada e salve as três credenciais temporárias em um arquivo externo ao repositório. Exporte o ID dessa conta como `SOLIDARY_AWS_ACCOUNT_ID` e o caminho do arquivo de credenciais de shell como `SOLIDARY_AWS_ENV_FILE`. Configure Docker, AWS CLI, kubectl, Helm e Terraform 1.10 ou superior.

```bash
make aws-preflight
make aws-plan
make aws-up
make aws-dr-up
```

Revise a previsão de custo e o plano antes de provisionar recursos. Os comandos de infraestrutura usam estado separado por região. A separação entre EKS principal e standby também é usada no kubeconfig e nos manifests.

O repositório contém os manifests-base do Kubernetes e a configuração de observabilidade. A branch `gitops-live` referencia os digests regionais das imagens aprovadas. Os arquivos de execução, credenciais e capturas intermediárias ficam fora do repositório.

## Referência

O código-base é o [monorepo oficial do hackathon](https://github.com/dougls/hackathon-DCLT).
