# FinOps da SolidaryTech

A política aplica `Project=SolidaryTech`, `Environment=Production` e `CostCenter=NGO-Core` nos recursos tagueáveis da infraestrutura. O identificador regional `RegionRole` permite comparar produção com recuperação. O bucket de estado recebe as mesmas tags no bootstrap. As políticas e o forecast permitem atribuir consumo à ONG antes de definir orçamento.

## Premissas do forecast

A projeção usa os valores públicos On-Demand em USD para us-east-1 e us-west-2, os dois control planes no suporte padrão, dois nós primários e um secundário, dois NAT Gateways e uma instância RDS PostgreSQL de 20 GB por região. Considera 730 horas no cenário contínuo. As hipóteses de SQS, DynamoDB, ECR e transferência estão no cálculo abaixo.

```bash
python3 scripts/forecast.py --lab-hours 4
```

A estimativa separa a operação contínua e as janelas do laboratório. Desligar os nodes economiza EC2. O EKS e o NAT Gateway continuam cobrando enquanto existirem. O procedimento de encerramento verifica os recursos das duas regiões e aponta o armazenamento residual do estado. Preços de New Relic, impostos, créditos educacionais, excesso de créditos de CPU e variações de transferência devem ser avaliados à parte.

Os preços podem ser conferidos pela [oferta regional de EC2](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/us-east-1/index.csv), [oferta regional de RDS](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/us-east-1/index.csv), [preço de EKS](https://aws.amazon.com/eks/pricing/), [preço de VPC](https://aws.amazon.com/vpc/pricing/), [preço do SQS](https://aws.amazon.com/sqs/pricing/) e [preço do DynamoDB](https://aws.amazon.com/dynamodb/pricing/on-demand/).

## Rightsizing e otimização

Use o painel **SolidaryTech FinOps · Capacidade** com tráfego representativo. Compare o p95 de uso de CPU e memória por serviço ao request e o pico ao limite. Quando houver folga durante a carga e as réplicas permanecerem prontas, reduza o request para o p95 mais margem, arredonde para cima e repita a mesma taxa de tráfego. Registre o antes e depois, incluindo p95 da API, erros e reinícios.

Recomendação AWS nativa: testar Graviton `t4g.medium`. No catálogo consultado, o preço Linux sob demanda nessas regiões passa de USD 0,0416/h para USD 0,0336/h. Com três nós durante 730 horas, a diferença teórica é USD 17,52/mês. Valide imagens ARM64 e compare latência, consumo e custo antes da adoção.

## Ajuste aplicado no laboratório

O ensaio comparou duas janelas de 135 segundos com intervalo de 0,45 s entre as requisições. A primeira processou 154 doações e a segunda, 150. A mediana no cliente passou de 427,2 ms para 439,8 ms. A amostra do serviço após o ajuste registrou 100% de respostas bem-sucedidas e 99,63% até 500 ms.

| Serviço | Request de CPU | Request de memória | Limite de memória |
| --- | --- | --- | --- |
| ONG | 75 → 25 mCPU | 96 → 104 MiB | 256 → 160 MiB |
| Doações | 100 → 35 mCPU | 96 → 32 MiB | 256 → 64 MiB |
| Voluntários | 75 → 25 mCPU | 128 → 176 MiB | 256 → 224 MiB |

Os pods Flask apresentaram picos de inicialização acima do novo request de CPU. Seus limites permitem essa margem e os requests devem ser reavaliados sob carga concorrente de cadastro. Os dois bancos RDS continuam na classe micro. A stack de observabilidade compacta mantém Grafana, Prometheus e Alertmanager em um pod durante o laboratório para respeitar o limite de pods do nó.
