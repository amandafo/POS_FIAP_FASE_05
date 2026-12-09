# SolidaryTech · Hackathon FIAP Fase 5

SolidaryTech reúne as APIs de cadastro de ONGs, processamento de doações e cadastro de voluntários. A doação é registrada no PostgreSQL e seu evento é enviado ao SQS. O cenário acadêmico usa pagamentos e dados fictícios.

| Serviço | Tecnologia | Dados | Porta local |
| --- | --- | --- | --- |
| `ngo-service` | Python e Flask | PostgreSQL | 28081 |
| `donation-service` | Go | PostgreSQL e SQS | 28082 |
| `volunteer-service` | Python e Flask | DynamoDB | 28083 |

A criação de doações aceita `Idempotency-Key`. A primeira requisição registra a doação e o evento em uma transação. Repetir a chave com o mesmo conteúdo devolve a mesma doação, com `Idempotent-Replayed: true`. Alterar o conteúdo devolve HTTP 409. O evento pode ser reenviado pelo SQS e tem um ID para deduplicação.

## Entrega

- [Relatório de entrega em PDF](https://github.com/amandafo/POS_FIAP_FASE_05/releases/download/fase-05-entrega/RELATORIO_SOLIDARYTECH.pdf)
- [Vídeo de demonstração](https://github.com/amandafo/POS_FIAP_FASE_05/releases/download/fase-05-entrega/SOLIDARYTECH_DEMONSTRACAO.mp4)
- [Guia de validação](docs/VALIDACAO.md)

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

O ambiente principal usa `us-east-1`. O standby em `us-west-2` tem EKS de capacidade reduzida, PostgreSQL gravável durante a recuperação, fila regional e dados de voluntários replicados. O perfil AWS Academy usa checkpoints PostgreSQL no S3 da segunda região. Use uma conta de laboratório autorizada e salve as três credenciais temporárias em um arquivo externo ao repositório. Exporte o ID dessa conta como `SOLIDARY_AWS_ACCOUNT_ID` e o caminho do arquivo de credenciais de shell como `SOLIDARY_AWS_ENV_FILE`. Configure Docker, AWS CLI, kubectl, Helm e Terraform 1.10 ou superior.

```bash
make aws-preflight
make aws-plan
make aws-up
make aws-dr-up
make aws-platform
make aws-init
make aws-deliver
make aws-open
```

O alvo `make aws-standby-ready` provisiona, inicializa e publica o standby em sequência. A aplicação primária precisa estar implantada. A entrega exige o CI aprovado no commit, credenciais da AWS e acesso de escrita ao repositório de GitOps. O standby permanece passivo até o teste de failover.

| Interface | Endereço no laboratório |
| --- | --- |
| Grafana e painéis de SRE e capacidade | [127.0.0.1:33200](http://127.0.0.1:33200) |
| Argo CD principal | [127.0.0.1:38080](http://127.0.0.1:38080) |
| Prometheus | [127.0.0.1:39090](http://127.0.0.1:39090) |
| Alertmanager | [127.0.0.1:39093](http://127.0.0.1:39093) |

O login inicial do Grafana usa `admin` e a senha gerada em `grafana-password` no diretório externo de execução. O exemplo de teste AWS está em [Validação](docs/VALIDACAO.md).

Revise a previsão de custo e o plano antes de provisionar recursos. Os comandos de infraestrutura usam estado separado por região. A separação entre EKS principal e standby também é usada no kubeconfig e nos manifests.

O repositório contém os manifests-base do Kubernetes e a configuração de observabilidade. A branch `gitops-live` referencia os digests regionais das imagens aprovadas. Os arquivos de execução, credenciais e capturas intermediárias ficam fora do repositório.

O Argo CD requer uma chave SSH de leitura do repositório em `github-deploy-key` no diretório externo de execução. Use `SOLIDARY_RUN_DIR` para selecionar esse diretório. O arquivo opcional `integrations.env` recebe `NEW_RELIC_LICENSE_KEY`, `PAGERDUTY_ROUTING_KEY` e `DISCORD_WEBHOOK_URL`. Use canais do ambiente de demonstração. O arquivo pode conter `SOLIDARY_CHAOS_TOKEN` para habilitar o ensaio autenticado de falhas.

Consulte o [plano de continuidade](docs/PCN.md), os [SLOs](docs/SRE.md), o [fluxo de incidentes](docs/ITSM.md) e o [forecast de custos](docs/FINOPS.md). Ao finalizar a janela, o comando `make aws-down` desmonta as duas regiões e elimina os dados de demonstração dessas instâncias. Os buckets de estado e backup permanecem disponíveis, com custo de armazenamento.

## Referência

O código-base é o [monorepo oficial do hackathon](https://github.com/dougls/hackathon-DCLT).
